from contextlib import contextmanager
import logging
import threading
from datetime import datetime, timezone
from typing import Optional

from sqlalchemy import text
from sqlalchemy.orm import Session
from web3 import Web3
from web3.exceptions import TimeExhausted, TransactionNotFound

from app.core.config import settings
from app.core.database import SessionLocal
from app.models.blockchain import BlockchainTransaction, BlockchainTxStatus
from app.models.vote import Vote
from app.utils.security import generate_vote_hash

logger = logging.getLogger(__name__)

# Kunci thread-level + MySQL advisory lock lintas-worker agar nonce transaksi berurutan.
_SUBMIT_LOCK = threading.Lock()


@contextmanager
def _distributed_submit_lock(db: Session):
    """Kunci pengambilan nonce secara aman baik intra-proses maupun lintas-worker (MySQL)."""
    with _SUBMIT_LOCK:
        bind = db.get_bind()
        is_mysql = bind is not None and bind.dialect.name == "mysql"
        lock_conn = None
        acquired_mysql = False
        try:
            if is_mysql:
                # Gunakan koneksi khusus terisolasi agar db.commit() di tengah blok
                # tidak melepaskan koneksi ke pool sebelum RELEASE_LOCK dijalankan.
                lock_conn = bind.connect().execution_options(isolation_level="AUTOCOMMIT")
                res = lock_conn.execute(text("SELECT GET_LOCK('geuchik_bc_submit', 15)")).scalar()
                acquired_mysql = bool(res == 1)
                if not acquired_mysql:
                    raise RuntimeError("Gagal memperoleh lock pengiriman transaksi blockchain (timeout).")
            yield
        finally:
            if lock_conn is not None:
                try:
                    if acquired_mysql:
                        lock_conn.execute(text("SELECT RELEASE_LOCK('geuchik_bc_submit')"))
                except Exception:  # noqa: BLE001
                    pass
                try:
                    lock_conn.close()
                except Exception:  # noqa: BLE001
                    pass

# ABI kontrak ElectionAudit (storeVoteHash, verifyVoteHash, dan event VoteHashStored).
CONTRACT_ABI = [
    {
        "anonymous": False,
        "inputs": [
            {"indexed": True, "internalType": "uint256", "name": "voteId", "type": "uint256"},
            {"indexed": False, "internalType": "string", "name": "voteHash", "type": "string"},
            {"indexed": False, "internalType": "uint256", "name": "timestamp", "type": "uint256"},
        ],
        "name": "VoteHashStored",
        "type": "event",
    },
    {
        "inputs": [
            {"internalType": "uint256", "name": "voteId", "type": "uint256"},
            {"internalType": "string", "name": "voteHash", "type": "string"},
        ],
        "name": "storeVoteHash",
        "outputs": [],
        "stateMutability": "nonpayable",
        "type": "function",
    },
    {
        "inputs": [
            {"internalType": "uint256", "name": "voteId", "type": "uint256"},
            {"internalType": "string", "name": "voteHash", "type": "string"},
        ],
        "name": "verifyVoteHash",
        "outputs": [{"internalType": "bool", "name": "", "type": "bool"}],
        "stateMutability": "view",
        "type": "function",
    },
    {
        "inputs": [{"internalType": "uint256", "name": "", "type": "uint256"}],
        "name": "voteHashes",
        "outputs": [{"internalType": "string", "name": "", "type": "string"}],
        "stateMutability": "view",
        "type": "function",
    },
]


def _utc_naive_now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _format_tx_hash(tx_hash) -> str:
    """Normalisasi hash transaksi dengan prefix 0x agar konsisten di web3 v6/v7/v8."""
    if hasattr(tx_hash, "to_0x_hex"):
        return tx_hash.to_0x_hex()
    raw = tx_hash.hex() if hasattr(tx_hash, "hex") else str(tx_hash)
    return raw if raw.startswith("0x") else f"0x{raw}"


def is_blockchain_configured() -> bool:
    return bool(
        settings.BLOCKCHAIN_RPC_URL
        and settings.BLOCKCHAIN_PRIVATE_KEY
        and settings.BLOCKCHAIN_CONTRACT_ADDRESS
    )


def _build_web3() -> Web3:
    return Web3(Web3.HTTPProvider(settings.BLOCKCHAIN_RPC_URL, request_kwargs={"timeout": 8}))


def get_connected_contract():
    """Buat satu koneksi Web3 + instance kontrak untuk dipakai ulang saat batch."""
    if not is_blockchain_configured():
        return None, None
    try:
        w3 = _build_web3()
        if not w3.is_connected():
            return None, None
        contract = w3.eth.contract(
            address=Web3.to_checksum_address(settings.BLOCKCHAIN_CONTRACT_ADDRESS),
            abi=CONTRACT_ABI,
        )
        return w3, contract
    except Exception as exc:  # noqa: BLE001
        logger.warning("Gagal menghubungkan ke node blockchain: %s", exc)
        return None, None


def get_on_chain_stored_vote_ids(contract=None) -> Optional[set[int]]:
    """Ambil seluruh voteId dari event VoteHashStored untuk mendeteksi data hilang di DB."""
    if contract is None:
        _, contract = get_connected_contract()
    if contract is None:
        return None
    try:
        logs = contract.events.VoteHashStored().get_logs(from_block=0)
        return {int(entry["args"]["voteId"]) for entry in logs}
    except Exception as exc:  # noqa: BLE001
        logger.warning("Gagal membaca log event VoteHashStored: %s", exc)
        return None


def _recover_tx_from_events(contract, vote_id: int) -> tuple[Optional[str], Optional[int]]:
    """Cari tx_hash & block_number dari event VoteHashStored jika belum tersimpan di DB."""
    try:
        logs = contract.events.VoteHashStored().get_logs(
            from_block=0,
            argument_filters={"voteId": vote_id},
        )
        if logs:
            entry = logs[-1]
            return _format_tx_hash(entry["transactionHash"]), int(entry["blockNumber"])
    except Exception:  # noqa: BLE001
        pass
    return None, None


def submit_vote_to_blockchain(tx_id: int, vote_id: int, vote_hash: str) -> str:
    """Kirim hash suara ke smart contract dan kembalikan status terkini ('confirmed'|'pending'|'failed'|'unconfigured').

    Mengamankan transaction_hash segera setelah broadcast sehingga timeout receipt
    tetap berstatus 'pending' (tidak menimpa sebagai 'failed' atau mengirim ulang duplikat).
    """
    db: Session = SessionLocal()
    try:
        tx_record = (
            db.query(BlockchainTransaction)
            .filter(BlockchainTransaction.id == tx_id)
            .first()
        )
        if not tx_record:
            logger.error("Blockchain transaction id=%s tidak ditemukan.", tx_id)
            return "failed"

        if not is_blockchain_configured():
            logger.warning(
                "Konfigurasi blockchain belum lengkap; transaksi vote_id=%s tetap PENDING.",
                vote_id,
            )
            tx_record.status = BlockchainTxStatus.pending
            tx_record.contract_address = settings.BLOCKCHAIN_CONTRACT_ADDRESS
            db.commit()
            return "unconfigured"

        try:
            w3, contract = get_connected_contract()
            if w3 is None or contract is None:
                raise RuntimeError("Tidak dapat terhubung ke Web3 provider")

            # 1. Jika sudah ada transaction_hash sebelumnya (mis. timeout receipt), cek statusnya dulu!
            if tx_record.transaction_hash:
                try:
                    existing_receipt = w3.eth.get_transaction_receipt(tx_record.transaction_hash)
                    if existing_receipt.status == 1:
                        tx_record.contract_address = settings.BLOCKCHAIN_CONTRACT_ADDRESS
                        tx_record.status = BlockchainTxStatus.confirmed
                        tx_record.block_number = existing_receipt.blockNumber
                        if tx_record.confirmed_at is None:
                            tx_record.confirmed_at = _utc_naive_now()
                        db.commit()
                        return "confirmed"
                    # Tx lama benar-benar revert di blok -> izinkan kirim ulang di bawah.
                    tx_record.transaction_hash = None
                    tx_record.status = BlockchainTxStatus.failed
                    db.commit()
                except TransactionNotFound:
                    try:
                        w3.eth.get_transaction(tx_record.transaction_hash)
                        # Masih menunggu konfirmasi di mempool -> jangan kirim duplikat!
                        tx_record.status = BlockchainTxStatus.pending
                        db.commit()
                        return "pending"
                    except TransactionNotFound:
                        # Tx hilang/dropped dari mempool -> izinkan kirim ulang.
                        tx_record.transaction_hash = None

            # 2. Idempotensi: jika hash sudah tercatat on-chain, pulihkan detail tx tanpa mengirim ulang.
            try:
                already_stored = bool(
                    contract.functions.verifyVoteHash(vote_id, vote_hash).call()
                )
            except Exception as exc:  # noqa: BLE001
                logger.warning(
                    "Gagal mengecek hash on-chain untuk vote_id=%s: %s", vote_id, exc
                )
                already_stored = False

            if already_stored:
                tx_record.contract_address = settings.BLOCKCHAIN_CONTRACT_ADDRESS
                if not tx_record.transaction_hash:
                    rec_hash, rec_block = _recover_tx_from_events(contract, vote_id)
                    if rec_hash:
                        tx_record.transaction_hash = rec_hash
                    if rec_block is not None:
                        tx_record.block_number = rec_block
                tx_record.status = BlockchainTxStatus.confirmed
                if tx_record.confirmed_at is None:
                    tx_record.confirmed_at = _utc_naive_now()
                db.commit()
                return "confirmed"

            account = w3.eth.account.from_key(settings.BLOCKCHAIN_PRIVATE_KEY)

            with _distributed_submit_lock(db):
                nonce = w3.eth.get_transaction_count(account.address, "pending")
                transaction = contract.functions.storeVoteHash(vote_id, vote_hash).build_transaction({
                    "from": account.address,
                    "chainId": w3.eth.chain_id,
                    "gas": 200000,
                    "gasPrice": w3.eth.gas_price,
                    "nonce": nonce,
                })

                signed_txn = w3.eth.account.sign_transaction(
                    transaction, private_key=settings.BLOCKCHAIN_PRIVATE_KEY
                )
                raw_tx = getattr(signed_txn, "rawTransaction", None) or getattr(
                    signed_txn, "raw_transaction", None
                )
                tx_hash = w3.eth.send_raw_transaction(raw_tx)

                # Simpan tx_hash segera sebelum menunggu receipt agar rekonsiliasi aman bila timeout.
                tx_record.contract_address = settings.BLOCKCHAIN_CONTRACT_ADDRESS
                tx_record.transaction_hash = _format_tx_hash(tx_hash)
                tx_record.status = BlockchainTxStatus.pending
                db.commit()

            # Tunggu konfirmasi di luar lock agar tidak memblokir pemilih lain.
            try:
                receipt = w3.eth.wait_for_transaction_receipt(tx_hash, timeout=25)
            except TimeExhausted:
                logger.warning(
                    "Timeout menunggu receipt blockchain vote_id=%s (tx=%s), tetap PENDING.",
                    vote_id,
                    tx_record.transaction_hash,
                )
                tx_record.status = BlockchainTxStatus.pending
                db.commit()
                return "pending"

            if receipt.status == 1:
                tx_record.status = BlockchainTxStatus.confirmed
                tx_record.block_number = receipt.blockNumber
                tx_record.confirmed_at = _utc_naive_now()
                db.commit()
                return "confirmed"

            tx_record.status = BlockchainTxStatus.failed
            db.commit()
            return "failed"
        except Exception as exc:  # noqa: BLE001 - kegagalan koneksi/node
            logger.error("Blockchain transaction gagal untuk vote_id=%s: %s", vote_id, exc)
            tx_record.status = (
                BlockchainTxStatus.pending if tx_record.transaction_hash else BlockchainTxStatus.failed
            )
            db.commit()
            return "pending" if tx_record.transaction_hash else "failed"
    finally:
        db.close()


def verify_vote_on_chain(vote_id: int, vote_hash: str, contract=None) -> Optional[bool]:
    """Kembalikan True/False dari kontrak, atau None jika blockchain tidak tersedia."""
    if contract is None:
        _, contract = get_connected_contract()
    if contract is None:
        return None

    try:
        return bool(contract.functions.verifyVoteHash(vote_id, vote_hash).call())
    except Exception as exc:  # noqa: BLE001
        logger.warning("Verifikasi on-chain gagal untuk vote_id=%s: %s", vote_id, exc)
        return None


def retry_pending_blockchain_transactions(limit: int = 100) -> dict:
    """Kirim ulang transaksi blockchain yang masih pending/gagal."""
    db: Session = SessionLocal()
    tasks: list[tuple[int, int, str]] = []
    try:
        rows = (
            db.query(BlockchainTransaction)
            .filter(
                BlockchainTransaction.status.in_(
                    [BlockchainTxStatus.pending, BlockchainTxStatus.failed]
                )
            )
            .order_by(BlockchainTransaction.id.asc())
            .limit(limit)
            .all()
        )
        for tx in rows:
            vote = db.query(Vote).filter(Vote.id == tx.vote_id).first()
            if not vote:
                tx.status = BlockchainTxStatus.failed
                continue
            tasks.append((tx.id, vote.id, vote.vote_hash))
        db.commit()
    finally:
        db.close()

    for tx_id, vote_id, vote_hash in tasks:
        submit_vote_to_blockchain(tx_id, vote_id, vote_hash)

    summary_db: Session = SessionLocal()
    try:
        count = lambda st: (  # noqa: E731
            summary_db.query(BlockchainTransaction)
            .filter(BlockchainTransaction.status == st)
            .count()
        )
        return {
            "attempted": len(tasks),
            "pending": count(BlockchainTxStatus.pending),
            "failed": count(BlockchainTxStatus.failed),
            "confirmed": count(BlockchainTxStatus.confirmed),
        }
    finally:
        summary_db.close()


def get_on_chain_vote_hash(vote_id: int, contract=None) -> Optional[str]:
    """Ambil string voteHash yang tersimpan on-chain ('' bila belum ada, None jika RPC mati)."""
    if contract is None:
        _, contract = get_connected_contract()
    if contract is None:
        return None
    try:
        return str(contract.functions.voteHashes(vote_id).call() or "")
    except Exception as exc:  # noqa: BLE001
        logger.warning("Gagal membaca voteHashes(%s): %s", vote_id, exc)
        return None


def resync_missing_on_chain_votes(election_id: Optional[int] = None, limit: int = 200) -> dict:
    """Sinkronkan ulang hash suara valid yang belum ada di smart contract (mis. pasca restart Hardhat).

    Keamanan:
    - Menolak menyinkronkan suara bila hash DB tidak cocok dengan SHA-256 kanonik (skipped_tampered).
    - Menolak menimpa jika smart contract sudah menyimpan hash berbeda (skipped_conflict).
    """
    _, contract = get_connected_contract()
    if contract is None:
        raise RuntimeError("Node blockchain tidak terhubung.")

    db: Session = SessionLocal()
    tasks: list[tuple[int, int, str]] = []
    skipped_tampered = 0
    skipped_conflict = 0
    confirmed_now = 0
    failed_now = 0
    pending_now = 0

    try:
        query = db.query(Vote).order_by(Vote.id.asc())
        if election_id is not None:
            query = query.filter(Vote.election_id == election_id)
        votes = query.limit(limit).all()

        for vote in votes:
            recomputed = generate_vote_hash(
                vote_id=vote.id,
                election_id=vote.election_id,
                candidate_id=vote.candidate_id,
                voted_at=vote.voted_at,
            )
            if recomputed != vote.vote_hash:
                skipped_tampered += 1
                continue

            on_chain_hash = get_on_chain_vote_hash(vote.id, contract=contract)
            if on_chain_hash is None:
                raise RuntimeError("Koneksi node blockchain terputus saat sinkronisasi.")

            tx_record = (
                db.query(BlockchainTransaction)
                .filter(BlockchainTransaction.vote_id == vote.id)
                .first()
            )

            if on_chain_hash == vote.vote_hash:
                # Sudah cocok on-chain: pastikan catatan transaksi DB ikut sinkron.
                if tx_record is None:
                    tx_record = BlockchainTransaction(
                        vote_id=vote.id,
                        network=settings.BLOCKCHAIN_NETWORK,
                        contract_address=settings.BLOCKCHAIN_CONTRACT_ADDRESS,
                        status=BlockchainTxStatus.confirmed,
                    )
                    db.add(tx_record)
                tx_record.contract_address = settings.BLOCKCHAIN_CONTRACT_ADDRESS
                if not tx_record.transaction_hash or tx_record.block_number is None:
                    rec_hash, rec_block = _recover_tx_from_events(contract, vote.id)
                    if rec_hash:
                        tx_record.transaction_hash = rec_hash
                    if rec_block is not None:
                        tx_record.block_number = rec_block
                tx_record.status = BlockchainTxStatus.confirmed
                if tx_record.confirmed_at is None:
                    tx_record.confirmed_at = _utc_naive_now()
                continue

            if on_chain_hash != "":
                # Ada hash berbeda di blockchain -> indikasi manipulasi, jangan ditimpa.
                skipped_conflict += 1
                continue

            # Kosong di on-chain (mis. Hardhat baru restart): reset metadata tx lama lalu kirim ulang.
            if tx_record is None:
                tx_record = BlockchainTransaction(
                    vote_id=vote.id,
                    network=settings.BLOCKCHAIN_NETWORK,
                    contract_address=settings.BLOCKCHAIN_CONTRACT_ADDRESS,
                    status=BlockchainTxStatus.pending,
                )
                db.add(tx_record)
                db.flush()
            else:
                tx_record.contract_address = settings.BLOCKCHAIN_CONTRACT_ADDRESS
                tx_record.transaction_hash = None
                tx_record.block_number = None
                tx_record.confirmed_at = None
                tx_record.status = BlockchainTxStatus.pending

            tasks.append((tx_record.id, vote.id, vote.vote_hash))

        db.commit()
    finally:
        db.close()

    for tx_id, vote_id, vote_hash in tasks:
        res = submit_vote_to_blockchain(tx_id, vote_id, vote_hash)
        if res == "confirmed":
            confirmed_now += 1
        elif res == "pending":
            pending_now += 1
        else:
            failed_now += 1

    return {
        "attempted": len(tasks),
        "confirmed": confirmed_now,
        "pending": pending_now,
        "failed": failed_now,
        "skipped_tampered": skipped_tampered,
        "skipped_conflict": skipped_conflict,
    }
