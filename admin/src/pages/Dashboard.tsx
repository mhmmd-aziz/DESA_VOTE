import { useState, useEffect, useCallback } from 'react';
import {
  Users,
  CheckCircle,
  Vote,
  Box,
  RefreshCw,
  AlertCircle,
  ShieldCheck,
  Award,
  UserCircle,
  X,
  Megaphone,
  EyeOff,
  RotateCcw,
} from 'lucide-react';
import api from '../services/api';
import { BallotScanLoader, BallotLoadingOverlay } from '../components/BallotLoader';
import SystemVectorBanner from '../components/SystemVectorBanner';

interface CandidateTally {
  candidate_id: number;
  candidate_number: number;
  name: string;
  photo: string | null;
  vision: string | null;
  status: string;
  vote_count: number;
  percentage: number;
}

interface DashboardStats {
  election_id: number | null;
  election_name: string | null;
  election_status: string | null;
  quick_count_released: boolean;
  total_voters: number;
  verified_voters: number;
  total_voted: number;
  total_not_voted: number;
  vote_gap: number;
  participation_rate: number;
  total_candidates: number;
  blockchain_txs: number;
  blockchain_confirmed: number;
  blockchain_pending: number;
  blockchain_failed: number;
  results: CandidateTally[];
}

interface ElectionOption {
  id: number;
  name: string;
  status: string;
}

interface BlockchainRow {
  vote_id: number;
  election_id: number;
  db_hash: string;
  recomputed_hash: string;
  hash_valid: boolean;
  tx_status: string;
  tx_hash: string | null;
  block_number: number | null;
  on_chain_valid: boolean | null;
  is_valid: boolean;
  status: string;
}

interface BlockchainAuditSummary {
  configured: boolean;
  chain_connected: boolean;
  total_db_votes: number;
  valid_count: number;
  offchain_only_count?: number;
  invalid_count: number;
  pending_or_failed_count: number;
  on_chain_total_events: number | null;
  missing_from_db_vote_ids: number[];
  results: BlockchainRow[];
}

const Dashboard = () => {
  const [stats, setStats] = useState<DashboardStats | null>(null);
  const [elections, setElections] = useState<ElectionOption[]>([]);
  const [selectedElectionId, setSelectedElectionId] = useState<number | ''>('');
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [retrying, setRetrying] = useState(false);
  const [resyncing, setResyncing] = useState(false);
  const [releasingQuickCount, setReleasingQuickCount] = useState(false);
  const [verifying, setVerifying] = useState(false);
  const [overlayMessage, setOverlayMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [auditSummary, setAuditSummary] = useState<BlockchainAuditSummary | null>(null);
  const [showAuditModal, setShowAuditModal] = useState(false);

  const waitMinimum = (startedAt: number, minMs = 700) => {
    const elapsed = Date.now() - startedAt;
    return elapsed < minMs
      ? new Promise<void>((resolve) => setTimeout(resolve, minMs - elapsed))
      : Promise.resolve();
  };

  const loadDashboard = useCallback(async (electionIdParam?: number | '', initial = false) => {
    const startedAt = Date.now();
    if (initial) {
      setLoading(true);
    } else {
      setRefreshing(true);
      setOverlayMessage('Memuat Data Pemilihan');
    }
    setError(null);

    try {
      const targetId =
        electionIdParam !== undefined ? electionIdParam : selectedElectionId;
      const params = targetId ? { election_id: targetId } : undefined;
      const [statsRes, elecRes] = await Promise.all([
        api.get<DashboardStats>('/reports/dashboard', { params }),
        api.get<ElectionOption[]>('/elections/'),
      ]);
      await waitMinimum(startedAt, initial ? 650 : 750);
      setStats(statsRes.data);
      setElections(Array.isArray(elecRes.data) ? elecRes.data : []);
      if (targetId === '' && statsRes.data.election_id) {
        setSelectedElectionId(statsRes.data.election_id);
      }
    } catch (err: any) {
      console.error('Error fetching stats', err);
      await waitMinimum(startedAt, 500);
      setStats(null);
      setError(
        err.response?.data?.detail ||
        'Gagal memuat statistik dari server. Periksa koneksi backend Anda.'
      );
    } finally {
      if (initial) {
        setLoading(false);
      } else {
        setRefreshing(false);
        setOverlayMessage(null);
      }
    }
  }, [selectedElectionId]);

  useEffect(() => {
    void loadDashboard('', true);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const verifyBlockchain = async () => {
    const startedAt = Date.now();
    setVerifying(true);
    setOverlayMessage('Memverifikasi Integritas Blockchain');
    setError(null);
    try {
      const params = selectedElectionId ? { election_id: selectedElectionId } : undefined;
      const response = await api.get<BlockchainAuditSummary>('/blockchain/audit-summary', { params });
      await waitMinimum(startedAt, 800);
      setAuditSummary(response.data);
      setShowAuditModal(true);
      if (response.data.invalid_count > 0) {
        setError(
          `${response.data.invalid_count} temuan gagal verifikasi integritas. Periksa rincian audit blockchain.`
        );
      } else if ((response.data.offchain_only_count ?? 0) > 0) {
        setError(
          `Node blockchain tidak terjangkau saat audit (${response.data.offchain_only_count} transaksi baru terverifikasi off-chain).`
        );
      }
    } catch (err: any) {
      await waitMinimum(startedAt, 500);
      setError(
        err.response?.data?.detail ||
        'Gagal memverifikasi integritas blockchain. Periksa koneksi node.'
      );
    } finally {
      setVerifying(false);
      setOverlayMessage(null);
    }
  };

  const retryBlockchain = async () => {
    const startedAt = Date.now();
    setRetrying(true);
    setOverlayMessage('Mengirim Ulang Suara ke Smart Contract');
    setError(null);
    setNotice(null);
    try {
      const response = await api.post('/blockchain/retry');
      await waitMinimum(startedAt, 750);
      const result = response.data;
      setOverlayMessage(null);
      setNotice(
        `Kirim ulang selesai: ${result.confirmed} terkonfirmasi, ${result.pending} pending, ${result.failed} gagal (dari ${result.attempted} percobaan).`
      );
      await loadDashboard(selectedElectionId, false);
    } catch (err: any) {
      await waitMinimum(startedAt, 500);
      setError(
        err.response?.data?.detail ||
        'Gagal mengirim ulang transaksi blockchain. Periksa koneksi node.'
      );
    } finally {
      setRetrying(false);
      setOverlayMessage(null);
    }
  };

  const resyncBlockchain = async () => {
    const startedAt = Date.now();
    setResyncing(true);
    setOverlayMessage('Menyinkronkan Hash Suara Valid ke Smart Contract');
    setError(null);
    setNotice(null);
    try {
      const params = selectedElectionId ? { election_id: selectedElectionId } : undefined;
      const res = await api.post('/blockchain/resync', null, { params });
      const auditRes = await api.get<BlockchainAuditSummary>('/blockchain/audit-summary', { params });
      await waitMinimum(startedAt, 700);
      setAuditSummary(auditRes.data);
      const summary = res.data;
      setNotice(
        `Sinkronisasi chain selesai: ${summary.confirmed}/${summary.attempted} suara berhasil dicatat ulang ke smart contract.` +
        (summary.skipped_tampered > 0 ? ` (${summary.skipped_tampered} hash DB tidak cocok dilewati)` : '') +
        (summary.skipped_conflict > 0 ? ` (${summary.skipped_conflict} konflik hash on-chain dilewati)` : '')
      );
      await loadDashboard(selectedElectionId, false);
    } catch (err: any) {
      await waitMinimum(startedAt, 500);
      setError(
        err.response?.data?.detail ||
        'Gagal menyinkronkan ulang transaksi ke node blockchain.'
      );
    } finally {
      setResyncing(false);
      setOverlayMessage(null);
    }
  };

  const toggleQuickCountRelease = async () => {
    if (!stats?.election_id) return;
    const nextReleased = !stats.quick_count_released;
    const startedAt = Date.now();
    setReleasingQuickCount(true);
    setOverlayMessage(nextReleased ? 'Merilis Quick Count ke Pemilih' : 'Menutup Quick Count Publik');
    setError(null);
    setNotice(null);
    try {
      await api.post(`/elections/${stats.election_id}/quick-count`, { released: nextReleased });
      await waitMinimum(startedAt, 550);
      setNotice(
        nextReleased
          ? `Quick Count untuk "${stats.election_name}" telah DIRILIS dan kini dapat dilihat oleh pemilih di aplikasi mobile.`
          : `Quick Count untuk "${stats.election_name}" kembali DITUTUP dari tampilan publik pemilih.`
      );
      await loadDashboard(stats.election_id, false);
    } catch (err: any) {
      await waitMinimum(startedAt, 400);
      setError(
        err.response?.data?.detail ||
        'Gagal mengubah status rilis Quick Count.'
      );
    } finally {
      setReleasingQuickCount(false);
      setOverlayMessage(null);
    }
  };

  const totalVoters = stats?.total_voters ?? 0;
  const verifiedVoters = stats?.verified_voters ?? 0;
  const totalVoted = stats?.total_voted ?? 0;
  const totalNotVoted = stats?.total_not_voted ?? Math.max(0, totalVoters - totalVoted);
  const absVoteGap = Math.abs(totalNotVoted - totalVoted);
  const participationRate = stats?.participation_rate ?? 0;
  const unvotedRate = totalVoters ? Math.max(0, Math.round((100 - participationRate) * 100) / 100) : 0;
  const verifiedPercent = totalVoters
    ? Math.round((verifiedVoters / totalVoters) * 100)
    : 0;
  const sortedResults = [...(stats?.results ?? [])].sort((a, b) => b.vote_count - a.vote_count);
  const topVoteCount = sortedResults.length > 0 ? sortedResults[0].vote_count : 0;

  return (
    <div className="animate-fade-in">
      <header
        style={{
          marginBottom: '1.25rem',
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center',
          flexWrap: 'wrap',
          gap: '1rem',
        }}
      >
        <div>
          <div style={{ display: 'flex', alignItems: 'center', gap: '10px', flexWrap: 'wrap' }}>
            <h1 style={{ fontSize: '1.85rem', margin: 0 }}>Dashboard Overview</h1>
            {stats?.election_status && (
              <span
                style={{
                  fontSize: '0.72rem',
                  fontWeight: 800,
                  textTransform: 'uppercase',
                  letterSpacing: '0.6px',
                  padding: '4px 10px',
                  borderRadius: '999px',
                  background:
                    stats.election_status === 'active'
                      ? 'rgba(16, 185, 129, 0.14)'
                      : 'var(--bg-hover)',
                  color:
                    stats.election_status === 'active'
                      ? 'var(--success)'
                      : 'var(--text-secondary)',
                  border: '1px solid var(--border-color)',
                }}
              >
                {stats.election_status}
              </span>
            )}
            {stats?.election_id && (
              <span
                style={{
                  fontSize: '0.72rem',
                  fontWeight: 800,
                  textTransform: 'uppercase',
                  letterSpacing: '0.5px',
                  padding: '4px 10px',
                  borderRadius: '999px',
                  background: stats.quick_count_released
                    ? 'rgba(16, 185, 129, 0.14)'
                    : 'rgba(245, 158, 11, 0.14)',
                  color: stats.quick_count_released ? 'var(--success)' : 'var(--warning)',
                  border: '1px solid var(--border-color)',
                }}
              >
                {stats.quick_count_released ? 'Quick Count: Dirilis ke User' : 'Quick Count: Belum Dirilis'}
              </span>
            )}
          </div>
          <p style={{ color: 'var(--text-secondary)', marginTop: '4px', fontSize: '0.9rem' }}>
            {stats?.election_name
              ? `Sesi aktif: ${stats.election_name} · ${totalVoted} sudah memilih · ${totalNotVoted} belum memilih (selisih ${absVoteGap})`
              : 'Monitoring real-time pemilihan Geuchik Gampong'}
          </p>
        </div>
        <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap', alignItems: 'center' }}>
          {elections.length > 0 && (
            <select
              className="input-field"
              value={selectedElectionId}
              onChange={(e) => {
                const nextId = e.target.value ? Number(e.target.value) : '';
                setSelectedElectionId(nextId);
                void loadDashboard(nextId, false);
              }}
              aria-label="Pilih Sesi Pemilihan Dashboard"
              style={{ width: 'auto', minWidth: '215px', padding: '9px 12px', fontSize: '0.88rem' }}
            >
              {elections.map((el) => (
                <option key={el.id} value={el.id}>
                  {el.name} ({el.status})
                </option>
              ))}
            </select>
          )}
          <button
            className="btn btn-secondary"
            onClick={verifyBlockchain}
            disabled={verifying}
            title="Verifikasi hash suara terhadap smart contract"
            style={{ padding: '9px 14px', fontSize: '0.88rem' }}
          >
            <ShieldCheck size={16} style={{ animation: verifying ? 'spin 1s linear infinite' : undefined }} />
            {verifying ? 'Memeriksa...' : 'Audit Blockchain'}
          </button>
          {stats?.election_id && (
            <button
              className="btn btn-secondary"
              onClick={toggleQuickCountRelease}
              disabled={releasingQuickCount}
              title="Rilis atau tutup hasil Quick Count ke aplikasi pemilih (mobile)"
              style={{
                padding: '9px 14px',
                fontSize: '0.88rem',
                borderColor: stats.quick_count_released ? 'var(--success)' : 'var(--accent-primary)',
                color: stats.quick_count_released ? 'var(--success)' : 'var(--accent-primary)',
                background: stats.quick_count_released ? 'rgba(16, 185, 129, 0.12)' : 'var(--accent-bg-subtle)',
                fontWeight: 700,
              }}
            >
              {stats.quick_count_released ? <EyeOff size={16} /> : <Megaphone size={16} />}
              {releasingQuickCount
                ? 'Memproses...'
                : stats.quick_count_released
                  ? 'Tutup Quick Count'
                  : 'Rilis Quick Count'}
            </button>
          )}
          {(stats?.blockchain_pending ?? 0) > 0 || (stats?.blockchain_failed ?? 0) > 0 ? (
            <button
              className="btn btn-secondary"
              onClick={retryBlockchain}
              disabled={retrying}
              title="Kirim ulang hash suara yang belum tercatat on-chain"
              style={{ padding: '9px 14px', fontSize: '0.88rem' }}
            >
              <Box size={16} style={{ animation: retrying ? 'spin 1s linear infinite' : undefined }} />
              {retrying ? 'Mengirim...' : 'Kirim Ulang'}
            </button>
          ) : null}
          <button
            className="btn btn-primary"
            onClick={() => void loadDashboard(selectedElectionId, false)}
            disabled={refreshing}
            style={{ padding: '9px 16px', fontSize: '0.88rem' }}
          >
            <RefreshCw size={16} style={{ animation: refreshing ? 'spin 1s linear infinite' : undefined }} />
            {refreshing ? 'Memuat...' : 'Refresh Data'}
          </button>
        </div>
      </header>

      {notice && (
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: '10px',
            padding: '12px 16px',
            marginBottom: '1rem',
            borderRadius: '10px',
            backgroundColor: 'rgba(16, 185, 129, 0.12)',
            border: '1px solid var(--success)',
            color: 'var(--success)',
            fontSize: '0.9rem',
          }}
        >
          <CheckCircle size={18} style={{ flexShrink: 0 }} />
          <span>{notice}</span>
        </div>
      )}

      {error && (
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: '10px',
            padding: '12px 16px',
            marginBottom: '1.5rem',
            borderRadius: '10px',
            backgroundColor: 'rgba(239, 68, 68, 0.12)',
            border: '1px solid var(--danger)',
            color: 'var(--danger)',
            fontSize: '0.9rem',
          }}
        >
          <AlertCircle size={18} style={{ flexShrink: 0 }} />
          <span>{error}</span>
        </div>
      )}

      {loading ? (
        <div className="glass-panel" style={{ display: 'flex', justifyContent: 'center', padding: '4rem 1.5rem' }}>
          <BallotScanLoader size={195} message="Menyiapkan Dashboard Pemilihan" />
        </div>
      ) : (
        <>
          <div className="dashboard-grid">
            <div className="glass-panel stat-card">
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start' }}>
                <div>
                  <div className="stat-label">Total Pemilih (DPT)</div>
                  <div className="stat-value">{totalVoters.toLocaleString('id-ID')}</div>
                </div>
                <div
                  style={{
                    padding: '9px',
                    background: 'var(--accent-bg-subtle)',
                    borderRadius: '11px',
                    color: 'var(--accent-primary)',
                  }}
                >
                  <Users size={21} />
                </div>
              </div>
              <div style={{ fontSize: '0.82rem', color: 'var(--text-secondary)', marginTop: 'auto' }}>
                Warga terdaftar di DPT Gampong
              </div>
            </div>

            <div className="glass-panel stat-card">
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start' }}>
                <div>
                  <div className="stat-label">Biometrik Wajah</div>
                  <div className="stat-value">{verifiedVoters.toLocaleString('id-ID')}</div>
                </div>
                <div
                  style={{
                    padding: '9px',
                    background: 'rgba(16, 185, 129, 0.12)',
                    borderRadius: '11px',
                    color: 'var(--success)',
                  }}
                >
                  <CheckCircle size={21} />
                </div>
              </div>
              <div style={{ marginTop: 'auto' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.8rem', color: 'var(--text-secondary)', marginBottom: '5px' }}>
                  <span>Siap masuk bilik</span>
                  <strong style={{ color: 'var(--success)' }}>{verifiedPercent}%</strong>
                </div>
                <div style={{ height: '5px', borderRadius: '999px', background: 'rgba(148,163,184,0.18)', overflow: 'hidden' }}>
                  <div style={{ height: '100%', width: `${verifiedPercent}%`, background: 'var(--success)', borderRadius: '999px', transition: 'width 0.35s ease' }} />
                </div>
              </div>
            </div>

            <div className="glass-panel stat-card">
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start' }}>
                <div>
                  <div className="stat-label">Suara Masuk Sesi</div>
                  <div className="stat-value">{totalVoted.toLocaleString('id-ID')}</div>
                </div>
                <div
                  style={{
                    padding: '9px',
                    background: 'rgba(245, 158, 11, 0.12)',
                    borderRadius: '11px',
                    color: 'var(--warning)',
                  }}
                >
                  <Vote size={21} />
                </div>
              </div>
              <div style={{ marginTop: 'auto' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.8rem', color: 'var(--text-secondary)', marginBottom: '5px' }}>
                  <span>Sudah: <strong style={{ color: 'var(--success)' }}>{totalVoted}</strong> · Belum: <strong style={{ color: 'var(--danger)' }}>{totalNotVoted}</strong></span>
                  <strong style={{ color: 'var(--warning)' }}>{participationRate}%</strong>
                </div>
                <div style={{ height: '5px', borderRadius: '999px', background: 'rgba(148,163,184,0.18)', overflow: 'hidden' }}>
                  <div style={{ height: '100%', width: `${Math.min(100, participationRate)}%`, background: 'var(--warning)', borderRadius: '999px', transition: 'width 0.35s ease' }} />
                </div>
              </div>
            </div>

            <div className="glass-panel stat-card">
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start' }}>
                <div>
                  <div className="stat-label">Integritas Chain</div>
                  <div className="stat-value">{(stats?.blockchain_txs ?? 0).toLocaleString('id-ID')}</div>
                </div>
                <div
                  style={{
                    padding: '9px',
                    background: 'var(--accent-bg-subtle)',
                    borderRadius: '11px',
                    color: 'var(--accent-primary)',
                  }}
                >
                  <Box size={21} />
                </div>
              </div>
              <div style={{ fontSize: '0.82rem', color: 'var(--text-secondary)', marginTop: 'auto' }}>
                <span style={{ color: 'var(--success)', fontWeight: 700 }}>{stats?.blockchain_confirmed ?? 0}</span> terkonfirmasi ·{' '}
                <span>{stats?.blockchain_pending ?? 0} pending</span>
                {(stats?.blockchain_failed ?? 0) > 0 && (
                  <span style={{ color: 'var(--danger)', fontWeight: 700 }}> · {stats?.blockchain_failed} gagal</span>
                )}
              </div>
            </div>
          </div>

          {/* Balanced 2-Column Workspace: Rekapitulasi Suara + Vector Sistem & Aksi Cepat */}
          <div className="dashboard-workspace">
            {/* Rekapitulasi Perolehan Suara per Kandidat */}
            <section className="glass-panel" style={{ padding: '1.35rem 1.4rem' }}>
              <div
                style={{
                  display: 'flex',
                  justifyContent: 'space-between',
                  alignItems: 'center',
                  marginBottom: '1.1rem',
                  flexWrap: 'wrap',
                  gap: '0.75rem',
                }}
              >
                <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                  <div
                    style={{
                      padding: '8px',
                      borderRadius: '10px',
                      background: 'var(--accent-bg-subtle)',
                      color: 'var(--accent-primary)',
                      display: 'flex',
                    }}
                  >
                    <Award size={20} />
                  </div>
                  <div>
                    <h2 style={{ fontSize: '1.12rem', margin: 0 }}>Rekapitulasi Perolehan Suara</h2>
                    <p style={{ fontSize: '0.8rem', color: 'var(--text-secondary)', margin: 0 }}>
                      Hitung suara anonim dari surat suara sah ({totalVoted.toLocaleString('id-ID')} suara · {sortedResults.length} kandidat)
                    </p>
                  </div>
                </div>
              </div>

              {/* Ringkasan Selisih Pemilih: Sudah Memilih vs Belum Memilih */}
              <div
                style={{
                  padding: '0.9rem 1.05rem',
                  marginBottom: '1rem',
                  borderRadius: '12px',
                  background: 'var(--bg-secondary)',
                  border: '1px solid var(--border-color)',
                }}
              >
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '8px', marginBottom: '0.55rem' }}>
                  <div style={{ fontSize: '0.85rem', fontWeight: 700 }}>
                    Perbandingan Partisipasi DPT (Total {totalVoters.toLocaleString('id-ID')} Warga)
                  </div>
                  <span
                    style={{
                      fontSize: '0.76rem',
                      fontWeight: 700,
                      padding: '3px 9px',
                      borderRadius: '999px',
                      background: totalNotVoted > totalVoted ? 'rgba(239, 68, 68, 0.12)' : 'rgba(16, 185, 129, 0.14)',
                      color: totalNotVoted > totalVoted ? 'var(--danger)' : 'var(--success)',
                    }}
                  >
                    {totalNotVoted === totalVoted
                      ? 'Selisih: Imbang (0 pemilih)'
                      : totalNotVoted > totalVoted
                        ? `Selisih: ${absVoteGap} pemilih lebih banyak BELUM memilih`
                        : `Selisih: ${absVoteGap} pemilih lebih banyak SUDAH memilih`}
                  </span>
                </div>
                <div style={{ display: 'flex', gap: '16px', flexWrap: 'wrap', fontSize: '0.82rem', color: 'var(--text-secondary)', marginBottom: '0.5rem' }}>
                  <span>Sudah Memilih: <strong style={{ color: 'var(--success)' }}>{totalVoted.toLocaleString('id-ID')} ({participationRate}%)</strong></span>
                  <span>Belum Memilih: <strong style={{ color: 'var(--danger)' }}>{totalNotVoted.toLocaleString('id-ID')} ({unvotedRate}%)</strong></span>
                </div>
                <div style={{ display: 'flex', height: '8px', borderRadius: '999px', overflow: 'hidden', background: 'rgba(148,163,184,0.2)' }}>
                  <div style={{ width: `${Math.min(100, participationRate)}%`, background: 'var(--success)', transition: 'width 0.35s ease' }} />
                  <div style={{ width: `${Math.max(0, 100 - Math.min(100, participationRate))}%`, background: 'rgba(239, 68, 68, 0.45)', transition: 'width 0.35s ease' }} />
                </div>
              </div>

              {sortedResults.length === 0 ? (
                <div style={{ padding: '2.5rem 1rem', textAlign: 'center', color: 'var(--text-muted)' }}>
                  Belum ada kandidat terdaftar pada sesi pemilihan ini.
                </div>
              ) : (
                <div style={{ display: 'flex', flexDirection: 'column', gap: '0.85rem' }}>
                  {sortedResults.map((item) => {
                    const isLeading = topVoteCount > 0 && item.vote_count === topVoteCount;
                    return (
                      <div
                        key={item.candidate_id}
                        style={{
                          padding: '0.95rem 1.1rem',
                          borderRadius: '12px',
                          border: isLeading ? '1px solid var(--accent-primary)' : '1px solid var(--border-color)',
                          background: isLeading ? 'var(--accent-bg-subtle)' : 'var(--bg-secondary)',
                        }}
                      >
                        <div style={{ display: 'flex', alignItems: 'center', gap: '0.9rem', marginBottom: '0.55rem' }}>
                          <div
                            style={{
                              width: 44,
                              height: 44,
                              borderRadius: '10px',
                              overflow: 'hidden',
                              background: 'var(--bg-hover)',
                              display: 'flex',
                              alignItems: 'center',
                              justifyContent: 'center',
                              flexShrink: 0,
                              border: '1px solid var(--border-color)',
                            }}
                          >
                            {item.photo ? (
                              <img
                                src={item.photo}
                                alt={item.name}
                                style={{ width: '100%', height: '100%', objectFit: 'cover' }}
                              />
                            ) : (
                              <UserCircle size={28} style={{ color: 'var(--text-muted)' }} />
                            )}
                          </div>
                          <div style={{ flex: 1, minWidth: 0 }}>
                            <div style={{ display: 'flex', alignItems: 'center', gap: '7px', flexWrap: 'wrap' }}>
                              <span
                                style={{
                                  fontSize: '0.72rem',
                                  fontWeight: 800,
                                  padding: '2px 7px',
                                  borderRadius: '6px',
                                  background: 'var(--accent-primary)',
                                  color: '#fff',
                                }}
                              >
                                NO. {item.candidate_number}
                              </span>
                              <strong style={{ fontSize: '1rem' }}>{item.name}</strong>
                              {isLeading && (
                                <span
                                  style={{
                                    fontSize: '0.7rem',
                                    fontWeight: 700,
                                    color: 'var(--success)',
                                    background: 'rgba(16, 185, 129, 0.14)',
                                    padding: '2px 7px',
                                    borderRadius: '6px',
                                  }}
                                >
                                  Unggul Sementara
                                </span>
                              )}
                            </div>
                            {item.vision && (
                              <div
                                style={{
                                  fontSize: '0.78rem',
                                  color: 'var(--text-secondary)',
                                  marginTop: '2px',
                                  whiteSpace: 'nowrap',
                                  overflow: 'hidden',
                                  textOverflow: 'ellipsis',
                                }}
                              >
                                {item.vision}
                              </div>
                            )}
                          </div>
                          <div style={{ textAlign: 'right', flexShrink: 0 }}>
                            <div style={{ fontSize: '1.2rem', fontWeight: 800 }}>
                              {item.vote_count.toLocaleString('id-ID')} <span style={{ fontSize: '0.82rem', fontWeight: 600 }}>suara</span>
                            </div>
                            <div style={{ fontSize: '0.78rem', color: 'var(--text-secondary)', fontWeight: 600 }}>
                              {item.percentage}%
                            </div>
                          </div>
                        </div>
                        <div
                          style={{
                            height: '7px',
                            width: '100%',
                            background: 'rgba(148, 163, 184, 0.2)',
                            borderRadius: '999px',
                            overflow: 'hidden',
                          }}
                        >
                          <div
                            style={{
                              height: '100%',
                              width: `${Math.max(item.percentage, item.vote_count > 0 ? 3 : 0)}%`,
                              background: isLeading ? 'var(--accent-primary)' : 'var(--text-secondary)',
                              borderRadius: '999px',
                              transition: 'width 0.4s ease',
                            }}
                          />
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
            </section>

            {/* Generated Vector System Architecture & Aksi Cepat */}
            <SystemVectorBanner
              electionName={stats?.election_name}
              totalVoters={totalVoters}
              verifiedVoters={verifiedVoters}
              totalVoted={totalVoted}
              blockchainConfirmed={stats?.blockchain_confirmed ?? 0}
              blockchainPending={stats?.blockchain_pending ?? 0}
            />
          </div>
        </>
      )}

      {/* Modal Detail Audit Blockchain */}
      {showAuditModal && auditSummary && (
        <div
          style={{
            position: 'fixed',
            inset: 0,
            backgroundColor: 'rgba(0,0,0,0.75)',
            display: 'flex',
            justifyContent: 'center',
            alignItems: 'center',
            zIndex: 99999,
            padding: '1.5rem',
            backdropFilter: 'blur(6px)',
          }}
        >
          <div
            className="glass-panel"
            style={{
              width: '100%',
              maxWidth: '920px',
              maxHeight: '85vh',
              overflow: 'hidden',
              display: 'flex',
              flexDirection: 'column',
              padding: '1.5rem',
            }}
          >
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '1rem' }}>
              <div>
                <h2 style={{ margin: 0, fontSize: '1.3rem' }}>Laporan Verifikasi Integritas Blockchain</h2>
                <p style={{ margin: '4px 0 0 0', fontSize: '0.85rem', color: 'var(--text-secondary)' }}>
                  Node RPC: {auditSummary.chain_connected ? 'Terhubung' : 'Tidak Terhubung'} ·
                  Valid On-Chain: {auditSummary.valid_count}/{auditSummary.total_db_votes}
                  {(auditSummary.offchain_only_count ?? 0) > 0 &&
                    ` · Off-Chain Only: ${auditSummary.offchain_only_count}`}
                  {' · '}Pending/Gagal: {auditSummary.pending_or_failed_count}
                  {auditSummary.on_chain_total_events !== null && ` · Event On-Chain: ${auditSummary.on_chain_total_events}`}
                </p>
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
                {auditSummary.chain_connected && auditSummary.invalid_count > 0 && (
                  <button
                    className="btn btn-primary"
                    onClick={resyncBlockchain}
                    disabled={resyncing}
                    title="Kirim ulang hash suara valid yang hilang pasca restart node Hardhat lokal"
                    style={{ padding: '7px 12px', fontSize: '0.82rem' }}
                  >
                    <RotateCcw size={15} style={{ animation: resyncing ? 'spin 1s linear infinite' : undefined }} />
                    {resyncing ? 'Menyinkronkan...' : 'Sinkronkan Ulang ke Chain'}
                  </button>
                )}
                <button
                  onClick={() => setShowAuditModal(false)}
                  style={{ background: 'none', border: 'none', color: 'var(--text-muted)', cursor: 'pointer' }}
                >
                  <X size={22} />
                </button>
              </div>
            </div>

            {auditSummary.chain_connected && auditSummary.results.some((r) => r.status === 'on_chain_mismatch' && r.hash_valid) && (
              <div
                style={{
                  padding: '10px 14px',
                  marginBottom: '0.9rem',
                  borderRadius: '8px',
                  backgroundColor: 'rgba(245, 158, 11, 0.14)',
                  border: '1px solid var(--warning)',
                  color: 'var(--warning)',
                  fontSize: '0.85rem',
                }}
              >
                Catatan: Hash SHA-256 pada database MySQL cocok, namun tidak ditemukan di smart contract (umumnya terjadi setelah node Hardhat lokal di-restart). Klik <strong>Sinkronkan Ulang ke Chain</strong> untuk mencatat ulang suara valid tersebut ke blockchain.
              </div>
            )}

            {auditSummary.missing_from_db_vote_ids.length > 0 && (
              <div
                style={{
                  padding: '10px 14px',
                  marginBottom: '1rem',
                  borderRadius: '8px',
                  backgroundColor: 'rgba(239, 68, 68, 0.14)',
                  border: '1px solid var(--danger)',
                  color: 'var(--danger)',
                  fontSize: '0.86rem',
                }}
              >
                Peringatan: Ditemukan {auditSummary.missing_from_db_vote_ids.length} suara tercatat on-chain namun hilang dari DB (Vote ID: {auditSummary.missing_from_db_vote_ids.join(', ')}).
              </div>
            )}

            <div style={{ overflow: 'auto', flex: 1 }}>
              <table style={{ width: '100%', borderCollapse: 'collapse', fontSize: '0.85rem', textAlign: 'left' }}>
                <thead>
                  <tr style={{ borderBottom: '1px solid var(--border-color)', color: 'var(--text-secondary)' }}>
                    <th style={{ padding: '0.7rem' }}>Vote ID</th>
                    <th style={{ padding: '0.7rem' }}>Vote Hash (SHA-256)</th>
                    <th style={{ padding: '0.7rem' }}>Tx Hash On-Chain</th>
                    <th style={{ padding: '0.7rem' }}>Blok</th>
                    <th style={{ padding: '0.7rem' }}>Status Audit</th>
                  </tr>
                </thead>
                <tbody>
                  {auditSummary.results.length === 0 ? (
                    <tr>
                      <td colSpan={5} style={{ padding: '2rem', textAlign: 'center', color: 'var(--text-muted)' }}>
                        Belum ada suara untuk diverifikasi.
                      </td>
                    </tr>
                  ) : (
                    auditSummary.results.map((r) => (
                      <tr key={r.vote_id} style={{ borderBottom: '1px solid var(--border-color)' }}>
                        <td style={{ padding: '0.7rem', fontFamily: 'monospace' }}>#{r.vote_id}</td>
                        <td style={{ padding: '0.7rem', fontFamily: 'monospace' }}>
                          {r.db_hash.slice(0, 14)}...{r.db_hash.slice(-6)}
                        </td>
                        <td style={{ padding: '0.7rem', fontFamily: 'monospace' }}>
                          {r.tx_hash ? `${r.tx_hash.slice(0, 12)}...${r.tx_hash.slice(-6)}` : '-'}
                        </td>
                        <td style={{ padding: '0.7rem', fontFamily: 'monospace' }}>
                          {r.block_number ?? '-'}
                        </td>
                        <td style={{ padding: '0.7rem' }}>
                          <span
                            style={{
                              padding: '3px 8px',
                              borderRadius: '6px',
                              fontWeight: 700,
                              fontSize: '0.78rem',
                              background: r.is_valid
                                ? 'rgba(16, 185, 129, 0.14)'
                                : r.status === 'unverified_offchain_only'
                                  ? 'rgba(245, 158, 11, 0.14)'
                                  : 'rgba(239, 68, 68, 0.14)',
                              color: r.is_valid
                                ? 'var(--success)'
                                : r.status === 'unverified_offchain_only'
                                  ? 'var(--warning)'
                                  : 'var(--danger)',
                            }}
                          >
                            {r.status}
                          </span>
                        </td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      <BallotLoadingOverlay visible={Boolean(overlayMessage)} message={overlayMessage || 'Memproses data'} />

      <style>{`
        @keyframes spin { 100% { transform: rotate(360deg); } }
      `}</style>
    </div>
  );
};
export default Dashboard;
