import React, { useState, useEffect, useCallback } from 'react';
import { createPortal } from 'react-dom';
import { Calendar, PlayCircle, PauseCircle, Clock, Plus, Edit, Trash2, X, RefreshCw, AlertCircle } from 'lucide-react';
import api from '../services/api';
import { BallotScanLoader } from '../components/BallotLoader';

interface Election {
  id: number;
  name: string;
  description: string | null;
  start_at: string;
  end_at: string;
  status: string;
}

const Elections: React.FC = () => {
  const [elections, setElections] = useState<Election[]>([]);
  const [loading, setLoading] = useState(true);

  // Modals state
  const [showAddModal, setShowAddModal] = useState(false);
  const [showEditModal, setShowEditModal] = useState(false);
  const [selectedElection, setSelectedElection] = useState<Election | null>(null);

  // Add form state
  const [name, setName] = useState('');
  const [description, setDescription] = useState('');
  const [startAt, setStartAt] = useState('');
  const [endAt, setEndAt] = useState('');
  const [status, setStatus] = useState('active');
  const [formError, setFormError] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  // Edit form state
  const [editName, setEditName] = useState('');
  const [editDesc, setEditDesc] = useState('');
  const [editStart, setEditStart] = useState('');
  const [editEnd, setEditEnd] = useState('');
  const [editStatus, setEditStatus] = useState('active');
  const [editError, setEditError] = useState<string | null>(null);

  const fetchElections = useCallback(async () => {
    setLoading(true);
    try {
      const response = await api.get('/elections/');
      setElections(response.data);
    } catch (error) {
      console.error('Error fetching elections:', error);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void fetchElections();
  }, [fetchElections]);

  const getStatusColor = (st: string) => {
    switch (st) {
      case 'active':
        return 'var(--success)';
      case 'draft':
        return 'var(--text-muted)';
      case 'scheduled':
        return 'var(--accent-primary)';
      case 'completed':
        return 'var(--warning)';
      case 'cancelled':
        return 'var(--danger)';
      default:
        return 'var(--text-primary)';
    }
  };

  const toLocalInputValue = (iso?: string | null) => {
    if (!iso) return '';
    const d = new Date(iso);
    if (Number.isNaN(d.getTime())) return '';
    const pad = (n: number) => String(n).padStart(2, '0');
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
  };

  const handleCreateElection = async (e?: React.FormEvent) => {
    if (e) {
      e.preventDefault();
      e.stopPropagation();
    }
    setFormError(null);

    if (!name.trim() || !startAt || !endAt) {
      setFormError('Nama, waktu mulai, dan waktu berakhir wajib diisi.');
      return;
    }

    const startDate = new Date(startAt);
    const endDate = new Date(endAt);
    if (Number.isNaN(startDate.getTime()) || Number.isNaN(endDate.getTime())) {
      setFormError('Format waktu tidak valid.');
      return;
    }
    if (endDate <= startDate) {
      setFormError('Waktu berakhir harus setelah waktu mulai.');
      return;
    }

    setSubmitting(true);

    try {
      await api.post('/elections/', {
        name,
        description: description || null,
        start_at: startDate.toISOString(),
        end_at: endDate.toISOString(),
        status,
      });

      setShowAddModal(false);
      resetAddForm();
      fetchElections();
    } catch (err: any) {
      setFormError(err.response?.data?.detail || 'Gagal membuat sesi pemilihan.');
    } finally {
      setSubmitting(false);
    }
  };

  const resetAddForm = () => {
    setName('');
    setDescription('');
    setStartAt('');
    setEndAt('');
    setStatus('active');
    setFormError(null);
  };

  const openEditModal = (el: Election) => {
    setSelectedElection(el);
    setEditName(el.name);
    setEditDesc(el.description || '');
    setEditStart(toLocalInputValue(el.start_at));
    setEditEnd(toLocalInputValue(el.end_at));
    setEditStatus(el.status);
    setEditError(null);
    setShowEditModal(true);
  };

  const handleUpdateElection = async (e?: React.FormEvent) => {
    if (e) {
      e.preventDefault();
      e.stopPropagation();
    }
    if (!selectedElection) return;
    if (editStart && editEnd && new Date(editEnd) <= new Date(editStart)) {
      setEditError('Waktu berakhir harus setelah waktu mulai.');
      return;
    }
    setSubmitting(true);
    setEditError(null);

    try {
      await api.put(`/elections/${selectedElection.id}`, {
        name: editName.trim(),
        description: editDesc || null,
        start_at: editStart ? new Date(editStart).toISOString() : selectedElection.start_at,
        end_at: editEnd ? new Date(editEnd).toISOString() : selectedElection.end_at,
        status: editStatus,
      });

      setShowEditModal(false);
      await fetchElections();
    } catch (err: any) {
      setEditError(err.response?.data?.detail || 'Gagal memperbarui sesi pemilihan.');
    } finally {
      setSubmitting(false);
    }
  };

  const handleDeleteElection = async (id: number, electionName: string) => {
    if (window.confirm(`Yakin ingin menghapus sesi pemilihan "${electionName}"? Pemilihan yang sudah memiliki suara tidak dapat dihapus.`)) {
      try {
        await api.delete(`/elections/${id}`);
        fetchElections();
      } catch (err: any) {
        alert(err.response?.data?.detail || 'Gagal menghapus pemilihan.');
      }
    }
  };

  return (
    <div className="animate-fade-in">
      <header style={{ marginBottom: '2rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '1rem' }}>
        <div>
          <h1 style={{ fontSize: '2rem', marginBottom: '0.2rem' }}>Manajemen Pemilihan</h1>
          <p style={{ color: 'var(--text-secondary)' }}>Atur jadwal, periode, dan status sesi pemilihan Geuchik</p>
        </div>
        <div style={{ display: 'flex', gap: '10px' }}>
          <button onClick={fetchElections} className="btn btn-secondary" title="Segarkan Data">
            <RefreshCw size={18} />
          </button>
          <button onClick={() => setShowAddModal(true)} className="btn btn-primary">
            <Plus size={18} /> + Buat Pemilihan Baru
          </button>
        </div>
      </header>

      {loading ? (
        <div className="glass-panel" style={{ display: 'flex', justifyContent: 'center', padding: '3.5rem 1rem' }}>
          <BallotScanLoader size={175} message="Memuat jadwal pemilihan" />
        </div>
      ) : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: '1.2rem' }}>
          {elections.length === 0 ? (
            <div className="glass-panel" style={{ padding: '3rem', textAlign: 'center', color: 'var(--text-muted)' }}>
              Belum ada jadwal pemilihan. Klik tombol <strong>"+ Buat Pemilihan Baru"</strong> untuk memulai agenda pemilihan!
            </div>
          ) : (
            elections.map((election) => (
              <div
                key={election.id}
                className="glass-panel"
                style={{
                  padding: '1.5rem',
                  display: 'flex',
                  justifyContent: 'space-between',
                  alignItems: 'center',
                  flexWrap: 'wrap',
                  gap: '1rem',
                }}
              >
                <div style={{ display: 'flex', gap: '1.2rem', alignItems: 'center' }}>
                  <div
                    style={{
                      width: '52px',
                      height: '52px',
                      borderRadius: '12px',
                      background: 'var(--bg-hover)',
                      display: 'flex',
                      alignItems: 'center',
                      justifyContent: 'center',
                      color: getStatusColor(election.status),
                      flexShrink: 0,
                    }}
                  >
                    {election.status === 'active' ? (
                      <PlayCircle size={28} />
                    ) : election.status === 'scheduled' ? (
                      <Clock size={28} />
                    ) : (
                      <PauseCircle size={28} />
                    )}
                  </div>
                  <div>
                    <h3 style={{ fontSize: '1.2rem', margin: '0 0 4px 0', fontWeight: 600 }}>{election.name}</h3>
                    <p style={{ fontSize: '0.85rem', color: 'var(--text-secondary)', marginBottom: '6px' }}>
                      {election.description || 'Tidak ada deskripsi tambahan.'}
                    </p>
                    <div style={{ display: 'flex', gap: '1.2rem', color: 'var(--text-muted)', fontSize: '0.82rem', flexWrap: 'wrap' }}>
                      <span style={{ display: 'flex', alignItems: 'center', gap: '4px' }}>
                        <Calendar size={14} /> Mulai: {new Date(election.start_at).toLocaleString('id-ID')}
                      </span>
                      <span style={{ display: 'flex', alignItems: 'center', gap: '4px' }}>
                        <Calendar size={14} /> Berakhir: {new Date(election.end_at).toLocaleString('id-ID')}
                      </span>
                    </div>
                  </div>
                </div>

                <div style={{ display: 'flex', alignItems: 'center', gap: '1rem' }}>
                  <div
                    style={{
                      padding: '4px 12px',
                      border: `1px solid ${getStatusColor(election.status)}`,
                      color: getStatusColor(election.status),
                      borderRadius: '20px',
                      fontSize: '0.78rem',
                      fontWeight: 700,
                      textTransform: 'uppercase',
                      background: 'rgba(0,0,0,0.1)',
                    }}
                  >
                    {election.status}
                  </div>
                  <button onClick={() => openEditModal(election)} className="btn btn-secondary" style={{ padding: '6px 12px', fontSize: '0.82rem' }}>
                    <Edit size={14} /> Edit
                  </button>
                  <button
                    onClick={() => handleDeleteElection(election.id, election.name)}
                    className="btn"
                    style={{ padding: '6px 12px', fontSize: '0.82rem', background: 'rgba(239, 68, 68, 0.15)', color: 'var(--danger)', border: '1px solid rgba(239, 68, 68, 0.3)' }}
                  >
                    <Trash2 size={14} /> Hapus
                  </button>
                </div>
              </div>
            ))
          )}
        </div>
      )}

      {/* Modal: Tambah Pemilihan */}
      {showAddModal && createPortal(
        <div
          style={{
            position: 'fixed',
            top: 0,
            left: 0,
            width: '100vw',
            height: '100vh',
            backgroundColor: 'rgba(0, 0, 0, 0.75)',
            display: 'flex',
            justifyContent: 'center',
            alignItems: 'flex-start',
            zIndex: 99999,
            padding: '2.5rem 1rem',
            overflowY: 'auto',
            backdropFilter: 'blur(6px)',
          }}
        >
          <div className="glass-panel" style={{ width: '100%', maxWidth: '520px', padding: '2rem', position: 'relative', margin: 'auto 0', boxShadow: '0 10px 40px rgba(0, 0, 0, 0.6)' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '1.5rem' }}>
              <h2 style={{ fontSize: '1.3rem', fontWeight: 700 }}>Buat Sesi Pemilihan Baru</h2>
              <button onClick={() => setShowAddModal(false)} style={{ background: 'none', border: 'none', color: 'var(--text-muted)', cursor: 'pointer' }}>
                <X size={20} />
              </button>
            </div>

            {formError && (
              <div
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  gap: '10px',
                  padding: '10px 14px',
                  borderRadius: '8px',
                  backgroundColor: 'rgba(239, 68, 68, 0.12)',
                  border: '1px solid var(--danger)',
                  color: 'var(--danger)',
                  fontSize: '0.88rem',
                  marginBottom: '1rem',
                }}
              >
                <AlertCircle size={18} style={{ flexShrink: 0 }} />
                <span>{formError}</span>
              </div>
            )}

            <form
              onSubmit={(e) => {
                e.preventDefault();
                e.stopPropagation();
                void handleCreateElection(e);
              }}
              style={{ display: 'flex', flexDirection: 'column', gap: '1rem' }}
            >
              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>
                  Nama Pemilihan *
                </label>
                <input
                  type="text"
                  className="input-field"
                  placeholder="Contoh: Pemilihan Geuchik Periode 2026-2031"
                  value={name}
                  onChange={(e) => setName(e.target.value)}
                  required
                />
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Deskripsi</label>
                <textarea
                  className="input-field"
                  rows={2}
                  placeholder="Keterangan singkat pemilihan"
                  value={description}
                  onChange={(e) => setDescription(e.target.value)}
                  style={{ resize: 'vertical' }}
                />
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '1rem' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Waktu Mulai *</label>
                  <input
                    type="datetime-local"
                    className="input-field"
                    value={startAt}
                    onChange={(e) => setStartAt(e.target.value)}
                    required
                  />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Waktu Berakhir *</label>
                  <input
                    type="datetime-local"
                    className="input-field"
                    value={endAt}
                    onChange={(e) => setEndAt(e.target.value)}
                    required
                  />
                </div>
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Status Sesi</label>
                <select
                  className="input-field"
                  value={status}
                  onChange={(e) => setStatus(e.target.value)}
                  style={{ backgroundColor: 'var(--input-bg)' }}
                >
                  <option value="active">Active (Sedang Berlangsung)</option>
                  <option value="scheduled">Scheduled (Dijadwalkan)</option>
                  <option value="draft">Draft (Rancangan)</option>
                  <option value="completed">Completed (Selesai)</option>
                </select>
              </div>

              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '10px', marginTop: '1rem' }}>
                <button type="button" onClick={() => setShowAddModal(false)} className="btn btn-secondary">
                  Batal
                </button>
                <button
                  type="submit"
                  className="btn btn-primary"
                  disabled={submitting}
                >
                  {submitting ? 'Menyimpan...' : 'Simpan Pemilihan'}
                </button>
              </div>
            </form>
          </div>
        </div>,
        document.body
      )}

      {/* Modal: Edit Pemilihan */}
      {showEditModal && selectedElection && createPortal(
        <div
          style={{
            position: 'fixed',
            top: 0,
            left: 0,
            width: '100vw',
            height: '100vh',
            backgroundColor: 'rgba(0, 0, 0, 0.75)',
            display: 'flex',
            justifyContent: 'center',
            alignItems: 'flex-start',
            zIndex: 99999,
            padding: '2.5rem 1rem',
            overflowY: 'auto',
            backdropFilter: 'blur(6px)',
          }}
        >
          <div className="glass-panel" style={{ width: '100%', maxWidth: '520px', padding: '2rem', position: 'relative', margin: 'auto 0', boxShadow: '0 10px 40px rgba(0, 0, 0, 0.6)' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '1.5rem' }}>
              <h2 style={{ fontSize: '1.3rem', fontWeight: 700 }}>Edit Sesi Pemilihan</h2>
              <button onClick={() => setShowEditModal(false)} style={{ background: 'none', border: 'none', color: 'var(--text-muted)', cursor: 'pointer' }}>
                <X size={20} />
              </button>
            </div>

            {editError && (
              <div
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  gap: '10px',
                  padding: '10px 14px',
                  borderRadius: '8px',
                  backgroundColor: 'rgba(239, 68, 68, 0.12)',
                  border: '1px solid var(--danger)',
                  color: 'var(--danger)',
                  fontSize: '0.88rem',
                  marginBottom: '1rem',
                }}
              >
                <AlertCircle size={18} style={{ flexShrink: 0 }} />
                <span>{editError}</span>
              </div>
            )}

            <form
              onSubmit={(e) => {
                e.preventDefault();
                e.stopPropagation();
                void handleUpdateElection(e);
              }}
              style={{ display: 'flex', flexDirection: 'column', gap: '1rem' }}
            >
              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Nama Pemilihan</label>
                <input
                  type="text"
                  className="input-field"
                  value={editName}
                  onChange={(e) => setEditName(e.target.value)}
                  required
                />
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Deskripsi</label>
                <textarea
                  className="input-field"
                  rows={2}
                  value={editDesc}
                  onChange={(e) => setEditDesc(e.target.value)}
                />
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '1rem' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Waktu Mulai</label>
                  <input
                    type="datetime-local"
                    className="input-field"
                    value={editStart}
                    onChange={(e) => setEditStart(e.target.value)}
                  />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Waktu Berakhir</label>
                  <input
                    type="datetime-local"
                    className="input-field"
                    value={editEnd}
                    onChange={(e) => setEditEnd(e.target.value)}
                  />
                </div>
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Status Sesi</label>
                <select
                  className="input-field"
                  value={editStatus}
                  onChange={(e) => setEditStatus(e.target.value)}
                  style={{ backgroundColor: 'var(--input-bg)' }}
                >
                  <option value="active">Active (Sedang Berlangsung)</option>
                  <option value="scheduled">Scheduled (Dijadwalkan)</option>
                  <option value="draft">Draft</option>
                  <option value="completed">Completed (Selesai)</option>
                  <option value="cancelled">Cancelled (Dibatalkan)</option>
                </select>
              </div>

              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '10px', marginTop: '1rem' }}>
                <button type="button" onClick={() => setShowEditModal(false)} className="btn btn-secondary">
                  Batal
                </button>
                <button
                  type="submit"
                  className="btn btn-primary"
                  disabled={submitting}
                >
                  {submitting ? 'Menyimpan...' : 'Perbarui Sesi'}
                </button>
              </div>
            </form>
          </div>
        </div>,
        document.body
      )}
    </div>
  );
};

export default Elections;
