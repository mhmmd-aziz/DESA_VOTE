import { useState, useEffect, useCallback } from 'react';
import { Search, RefreshCw } from 'lucide-react';
import api from '../services/api';
import { BallotScanLoader } from '../components/BallotLoader';

interface AuditLog {
  id: number;
  user_id: number | null;
  action: string;
  entity_type: string | null;
  entity_id: number | null;
  ip_address: string | null;
  metadata_info?: Record<string, unknown> | null;
  created_at: string;
}

const PAGE_SIZE = 100;

const Audit = () => {
  const [logs, setLogs] = useState<AuditLog[]>([]);
  const [totalCount, setTotalCount] = useState<number>(0);
  const [loading, setLoading] = useState(true);
  const [loadingMore, setLoadingMore] = useState(false);
  const [search, setSearch] = useState('');

  const fetchLogs = useCallback(async (skip = 0, append = false, queryText = '') => {
    if (append) setLoadingMore(true);
    else setLoading(true);
    try {
      const trimmed = queryText.trim();
      const response = await api.get<AuditLog[]>('/audits/', {
        params: {
          skip,
          limit: PAGE_SIZE,
          ...(trimmed ? { search: trimmed } : {}),
        },
      });
      const headerTotal = Number(response.headers?.['x-total-count']);
      if (Number.isFinite(headerTotal) && headerTotal >= 0) {
        setTotalCount(headerTotal);
      }
      setLogs((prev) => (append ? [...prev, ...response.data] : response.data));
    } catch (error) {
      console.error('Error fetching audit logs:', error);
    } finally {
      setLoading(false);
      setLoadingMore(false);
    }
  }, []);

  useEffect(() => {
    const timer = window.setTimeout(() => {
      void fetchLogs(0, false, search);
    }, 250);
    return () => window.clearTimeout(timer);
  }, [fetchLogs, search]);

  const filteredLogs = logs;

  return (
    <div className="animate-fade-in">
      <header
        style={{
          marginBottom: '2rem',
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center',
          flexWrap: 'wrap',
          gap: '1rem',
        }}
      >
        <div>
          <h1 style={{ fontSize: '2rem', marginBottom: '0.2rem' }}>Audit Logs</h1>
          <p style={{ color: 'var(--text-secondary)' }}>
            Jejak rekam aktivitas sistem & integritas keamanan ({totalCount || logs.length} total catatan)
          </p>
        </div>
        <div style={{ display: 'flex', gap: '10px', alignItems: 'center' }}>
          <button
            onClick={() => void fetchLogs(0, false, search)}
            className="btn btn-secondary"
            title="Segarkan Log"
          >
            <RefreshCw size={18} />
          </button>
          <div style={{ position: 'relative' }}>
            <input
              type="text"
              placeholder="Cari aksi, entitas, detail..."
              className="input-field"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              style={{ paddingLeft: '2.5rem', width: '250px' }}
            />
            <Search
              size={18}
              style={{
                position: 'absolute',
                left: '12px',
                top: '50%',
                transform: 'translateY(-50%)',
                color: 'var(--text-muted)',
              }}
            />
          </div>
        </div>
      </header>

      <div className="glass-panel" style={{ overflowX: 'auto' }}>
        {loading ? (
          <div style={{ display: 'flex', justifyContent: 'center', padding: '3.5rem 1rem' }}>
            <BallotScanLoader size={175} message="Memuat audit logs" />
          </div>
        ) : (
          <table style={{ width: '100%', borderCollapse: 'collapse', textAlign: 'left' }}>
            <thead>
              <tr style={{ background: 'rgba(255,255,255,0.02)', borderBottom: '1px solid var(--glass-border)' }}>
                <th style={{ padding: '1.2rem 1rem', color: 'var(--text-secondary)', fontWeight: 500 }}>Waktu</th>
                <th style={{ padding: '1.2rem 1rem', color: 'var(--text-secondary)', fontWeight: 500 }}>Aksi</th>
                <th style={{ padding: '1.2rem 1rem', color: 'var(--text-secondary)', fontWeight: 500 }}>Entitas</th>
                <th style={{ padding: '1.2rem 1rem', color: 'var(--text-secondary)', fontWeight: 500 }}>ID Target</th>
                <th style={{ padding: '1.2rem 1rem', color: 'var(--text-secondary)', fontWeight: 500 }}>User ID</th>
                <th style={{ padding: '1.2rem 1rem', color: 'var(--text-secondary)', fontWeight: 500 }}>Detail</th>
              </tr>
            </thead>
            <tbody>
              {filteredLogs.length === 0 ? (
                <tr>
                  <td colSpan={6} style={{ padding: '2rem', textAlign: 'center', color: 'var(--text-muted)' }}>
                    {logs.length === 0 ? 'Belum ada log aktivitas.' : 'Tidak ada log yang cocok dengan pencarian.'}
                  </td>
                </tr>
              ) : (
                filteredLogs.map((log) => (
                  <tr
                    key={log.id}
                    style={{ borderBottom: '1px solid rgba(255,255,255,0.04)', transition: 'background 0.2s' }}
                  >
                    <td style={{ padding: '1rem', color: 'var(--text-secondary)', fontSize: '0.88rem', whiteSpace: 'nowrap' }}>
                      {new Date(log.created_at).toLocaleString('id-ID')}
                    </td>
                    <td style={{ padding: '1rem' }}>
                      <span
                        style={{
                          padding: '4px 8px',
                          background: log.action.includes('FAILED') || log.action.includes('BLOCKED')
                            ? 'rgba(239, 68, 68, 0.12)'
                            : 'var(--accent-bg-subtle)',
                          color:
                            log.action.includes('FAILED') || log.action.includes('BLOCKED')
                              ? 'var(--danger)'
                              : 'var(--accent-primary)',
                          borderRadius: '4px',
                          fontSize: '0.82rem',
                          fontWeight: 600,
                        }}
                      >
                        {log.action}
                      </span>
                    </td>
                    <td style={{ padding: '1rem', color: 'var(--text-primary)' }}>{log.entity_type || '-'}</td>
                    <td style={{ padding: '1rem', fontFamily: 'monospace', color: 'var(--text-secondary)' }}>
                      {log.entity_id ?? '-'}
                    </td>
                    <td style={{ padding: '1rem', fontFamily: 'monospace', color: 'var(--text-secondary)' }}>
                      {log.user_id ?? 'System'}
                    </td>
                    <td style={{ padding: '1rem', fontFamily: 'monospace', fontSize: '0.8rem', color: 'var(--text-secondary)' }}>
                      {log.metadata_info ? JSON.stringify(log.metadata_info) : '-'}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        )}
      </div>

      {logs.length < totalCount && (
        <div style={{ textAlign: 'center', marginTop: '1.25rem' }}>
          <button
            className="btn btn-secondary"
            onClick={() => void fetchLogs(logs.length, true, search)}
            disabled={loadingMore}
          >
            {loadingMore ? 'Memuat...' : `Muat Lebih Banyak (${logs.length}/${totalCount})`}
          </button>
        </div>
      )}
    </div>
  );
};
export default Audit;
