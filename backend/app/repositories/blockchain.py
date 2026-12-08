from sqlalchemy.orm import Session
from app.models.blockchain import BlockchainTransaction
from app.schemas.blockchain import BlockchainTxCreate

def create_blockchain_tx(db: Session, tx: BlockchainTxCreate):
    db_tx = BlockchainTransaction(
        vote_id=tx.vote_id,
        transaction_hash=tx.transaction_hash,
        network=tx.network,
        contract_address=tx.contract_address,
        status=tx.status
    )
    db.add(db_tx)
    db.commit()
    db.refresh(db_tx)
    return db_tx
