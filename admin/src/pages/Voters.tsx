import React, { useState, useEffect, useCallback } from 'react';
import { createPortal } from 'react-dom';
import {
  CheckCircle,
  XCircle,
  Trash2,
  Edit,
  Plus,
  RefreshCw,
  X,
  AlertCircle,
  UserCheck,
  ShieldCheck,
  KeyRound,
} from 'lucide-react';
import api from '../services/api';
import { BallotScanLoader } from '../components/BallotLoader';

interface Voter {
  id: number;
  user_id: number | null;
  nik: string;
  full_name: string;
  face_verified: boolean;
  has_voted: boolean;
  status: string;
  created_at: string;
}

interface ElectionOption {
  id: number;
  name: string;
  status: string;
}

const Voters: React.FC = () => {
  const [voters, setVoters] = useState<Voter[]>([]);
  const [elections, setElections] = useState<ElectionOption[]>([]);
  const [selectedElectionId, setSelectedElectionId] = useState<number | ''>('');
  const [totalVoters, setTotalVoters] = useState<number>(0);
  const [loading, setLoading] = useState(true);
  const [search, setSearch] = useState('');

  // Modals state
  const [showAddModal, setShowAddModal] = useState(false);
  const [showEditModal, setShowEditModal] = useState(false);
  const [showResetPwModal, setShowResetPwModal] = useState(false);
  const [selectedVoter, setSelectedVoter] = useState<Voter | null>(null);

  // Add form state
  const [nik, setNik] = useState('');
  const [fullName, setFullName] = useState('');
  const [formError, setFormError] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  // Edit form state
  const [editFullName, setEditFullName] = useState('');
  const [editNik, setEditNik] = useState('');
  const [editStatus, setEditStatus] = useState('verified');
  const [editError, setEditError] = useState<string | null>(null);

  // Reset password state
  const [newPassword, setNewPassword] = useState('');
  const [resetPwError, setResetPwError] = useState<string | null>(null);

  const fetchVoters = useCallback(async (electionIdOverride?: number | '') => {
    setLoading(true);
    try {
      const targetElection =
        electionIdOverride !== undefined ? electionIdOverride : selectedElectionId;
      const [votersRes, electionsRes] = await Promise.all([
        api.get<Voter[]>('/voters/', {
          params: {
            limit: 5000,
            ...(targetElection ? { election_id: targetElection } : {}),
          },
        }),
        api.get<ElectionOption[]>('/elections/'),
      ]);
      setVoters(votersRes.data);
      const headerTotal = Number(votersRes.headers?.['x-total-count']);
      setTotalVoters(Number.isFinite(headerTotal) && headerTotal > 0 ? headerTotal : votersRes.data.length);
      const elecList = Array.isArray(electionsRes.data) ? electionsRes.data : [];
      setElections(elecList);
    } catch (error) {
      console.error('Error fetching voters:', error);
    } finally {
      setLoading(false);
    }
  }, [selectedElectionId]);

  useEffect(() => {
    void fetchVoters();
  }, [fetchVoters]);

  const handleCreateVoter = async (e?: React.FormEvent) => {
    if (e) {
      e.preventDefault();
      e.stopPropagation();
    }

    if (nik.trim().length !== 16 || !/^\d+$/.test(nik.trim())) {
      setFormError('NIK harus terdiri dari 16 digit angka sesuai KTP.');
      return;
    }

    if (fullName.trim().length < 3) {
      setFormError('Nama lengkap warga minimal 3 karakter.');
      return;
    }

    setSubmitting(true);
    setFormError(null);

    try {
      await api.post('/voters/dpt', {
        nik: nik.trim(),
        full_name: fullName.trim(),
      });

      setShowAddModal(false);
      resetAddForm();
      await fetchVoters();
    } catch (err: any) {
      console.error('Registration error:', err);
      setFormError(err.response?.data?.detail || 'Gagal mendaftarkan data DPT warga.');
    } finally {
      setSubmitting(false);
    }
  };

  const resetAddForm = () => {
    setNik('');
    setFullName('');
    setFormError(null);
  };

  const openEditModal = (voter: Voter) => {
    setSelectedVoter(voter);
    setEditFullName(voter.full_name);
    setEditNik(voter.nik);
    setEditStatus(voter.status);
    setEditError(null);
    setShowEditModal(true);
  };

  const handleUpdateVoter = async (e?: React.FormEvent) => {
    if (e) {
      e.preventDefault();
      e.stopPropagation();
    }
    if (!selectedVoter) return;
    if (editNik.trim().length !== 16 || !/^\d+$/.test(editNik.trim())) {
      setEditError('NIK harus terdiri dari 16 digit angka sesuai KTP.');
      return;
    }
    setSubmitting(true);
    setEditError(null);

    try {
      await api.put(`/voters/${selectedVoter.id}`, {
        full_name: editFullName.trim(),
        nik: selectedVoter.user_id ? undefined : editNik.trim(),
        status: editStatus,
      });
      setShowEditModal(false);
      await fetchVoters();
    } catch (err: any) {
      setEditError(err.response?.data?.detail || 'Gagal memperbarui data pemilih.');
    } finally {
      setSubmitting(false);
    }
  };

  const openResetPwModal = (voter: Voter) => {
    setSelectedVoter(voter);
    setNewPassword('');
    setResetPwError(null);
    setShowResetPwModal(true);
  };

  const handleResetPassword = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedVoter) return;
    if (newPassword.length < 8) {
      setResetPwError('Kata sandi baru minimal 8 karakter.');
      return;
    }
    setSubmitting(true);
    setResetPwError(null);

    try {
      await api.post(`/voters/${selectedVoter.id}/reset-password`, {
        new_password: newPassword,
      });
      setShowResetPwModal(false);
      alert(`Kata sandi untuk ${selectedVoter.full_name} berhasil diatur ulang.`);
    } catch (err: any) {
      setResetPwError(err.response?.data?.detail || 'Gagal mengatur ulang kata sandi.');
    } finally {
      setSubmitting(false);
    }
  };

  const handleResetFace = async (voter: Voter) => {
    if (!window.confirm(`Reset biometrik wajah "${voter.full_name}"? Pemilih harus merekam wajah ulang dari aplikasi mobile.`)) {
      return;
    }
    try {
      await api.post(`/voters/${voter.id}/reset-face`);
      alert('Biometrik wajah berhasil direset.');
      await fetchVoters();
    } catch (err: any) {
      alert(err.response?.data?.detail || 'Gagal mereset biometrik wajah.');
    }
  };

  const handleDeleteVoter = async (id: number, name: string) => {
    if (window.confirm(`Yakin ingin menghapus data DPT pemilih "${name}"? Tindakan ini tidak dapat dibatalkan.`)) {
      try {
        await api.delete(`/voters/${id}`);
        await fetchVoters();
      } catch (err: any) {
        alert(err.response?.data?.detail || 'Gagal menghapus pemilih.');
      }
    }
  };

  const filteredVoters = voters.filter(
    (v) =>
      v.full_name.toLowerCase().includes(search.toLowerCase()) ||
      v.nik.includes(search)
  );

  return (
    <div className="animate-fade-in">
      <header style={{ marginBottom: '2rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '1rem' }}>
        <div>
          <h1 style={{ fontSize: '2rem', marginBottom: '0.2rem' }}>Daftar Pemilih Tetap (DPT)</h1>
          <p style={{ color: 'var(--text-secondary)' }}>
            Total {totalVoters.toLocaleString('id-ID')} warga terdaftar. Admin mendaftarkan NIK & Nama; warga mengaktifkan sandi dan merekam wajah di mobile.
          </p>
        </div>
        <div style={{ display: 'flex', gap: '10px' }}>
          <button onClick={() => void fetchVoters()} className="btn btn-secondary" title="Segarkan Data">
            <RefreshCw size={18} />
          </button>
          <button onClick={() => setShowAddModal(true)} className="btn btn-primary">
            <Plus size={18} /> + Tambah Warga ke DPT
          </button>
        </div>
      </header>

      <div
        style={{
          display: 'flex',
          alignItems: 'center',
          gap: '12px',
          padding: '14px 18px',
          backgroundColor: 'rgba(220, 38, 38, 0.08)',
          border: '1px solid rgba(220, 38, 38, 0.25)',
          borderRadius: '12px',
          marginBottom: '1.5rem',
          fontSize: '0.9rem',
          color: 'var(--text-primary)',
        }}
      >
        <ShieldCheck size={24} style={{ color: 'var(--accent-primary)', flexShrink: 0 }} />
        <div>
          <strong>Alur Pendaftaran:</strong> Panitia cukup menginput <strong>NIK & Nama</strong> warga di sini. Warga kemudian membuka aplikasi mobile, melakukan <strong>aktivasi akun</strong> dengan NIK mereka, dan <strong>merekam foto wajah</strong> mereka sendiri sebelum masuk bilik suara.
        </div>
      </div>

      <div style={{ marginBottom: '1.5rem', display: 'flex', gap: '1rem', flexWrap: 'wrap', alignItems: 'center' }}>
        <input
          type="text"
          className="input-field"
          placeholder="Cari berdasarkan NIK atau Nama Warga..."
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          style={{ maxWidth: '400px' }}
        />
        {elections.length > 0 && (
          <select
            className="input-field"
            value={selectedElectionId}
            onChange={(e) => setSelectedElectionId(e.target.value ? Number(e.target.value) : '')}
            style={{ width: 'auto', minWidth: '240px' }}
            aria-label="Filter Status Hak Suara per Sesi Pemilihan"
          >
            <option value="">Sesi Pemilihan Aktif / Terbaru</option>
            {elections.map((el) => (
              <option key={el.id} value={el.id}>
                {el.name} ({el.status})
              </option>
            ))}
          </select>
        )}
      </div>

      <div className="glass-panel" style={{ padding: '1rem', overflowX: 'auto' }}>
        {loading ? (
          <div style={{ display: 'flex', justifyContent: 'center', padding: '3.5rem 1rem' }}>
            <BallotScanLoader size={175} message="Memuat data DPT" />
          </div>
        ) : (
          <table style={{ width: '100%', borderCollapse: 'collapse', textAlign: 'left' }}>
            <thead>
              <tr style={{ borderBottom: '1px solid var(--glass-border)', color: 'var(--text-secondary)', fontSize: '0.9rem' }}>
                <th style={{ padding: '1rem' }}>NIK</th>
                <th style={{ padding: '1rem' }}>Nama Lengkap</th>
                <th style={{ padding: '1rem' }}>Akun Mobile</th>
                <th style={{ padding: '1rem' }}>Biometrik Wajah</th>
                <th style={{ padding: '1rem' }}>Status Hak Suara</th>
                <th style={{ padding: '1rem', textAlign: 'center' }}>Aksi</th>
              </tr>
            </thead>
            <tbody>
              {filteredVoters.length === 0 ? (
                <tr>
                  <td colSpan={6} style={{ padding: '3rem', textAlign: 'center', color: 'var(--text-muted)' }}>
                    Belum ada data warga di DPT yang cocok. Klik tombol <strong>"+ Tambah Warga ke DPT"</strong> untuk menambahkan NIK warga gampong!
                  </td>
                </tr>
              ) : (
                filteredVoters.map((voter) => (
                  <tr key={voter.id} style={{ borderBottom: '1px solid var(--border-color)', transition: 'background 0.2s' }}>
                    <td style={{ padding: '1rem', fontFamily: 'monospace', fontWeight: 600, fontSize: '0.95rem' }}>
                      {voter.nik}
                    </td>
                    <td style={{ padding: '1rem', fontWeight: 600 }}>
                      {voter.full_name}
                      {voter.status === 'blocked' && (
                        <span style={{ marginLeft: '8px', fontSize: '0.72rem', color: 'var(--danger)', fontWeight: 700 }}>
                          [DIBLOKIR]
                        </span>
                      )}
                    </td>

                    <td style={{ padding: '1rem' }}>
                      {voter.user_id ? (
                        <span style={{ display: 'inline-flex', alignItems: 'center', gap: '6px', color: 'var(--success)', fontSize: '0.88rem', fontWeight: 600 }}>
                          <UserCheck size={16} /> Aktif (User #{voter.user_id})
                        </span>
                      ) : (
                        <span style={{ display: 'inline-flex', alignItems: 'center', gap: '6px', color: 'var(--text-muted)', fontSize: '0.88rem' }}>
                          <XCircle size={16} /> Belum Aktivasi
                        </span>
                      )}
                    </td>

                    <td style={{ padding: '1rem' }}>
                      {voter.face_verified ? (
                        <span style={{ display: 'inline-flex', alignItems: 'center', gap: '6px', color: 'var(--success)', fontSize: '0.88rem', fontWeight: 600 }}>
                          <CheckCircle size={16} /> Terdaftar & Terverifikasi
                        </span>
                      ) : (
                        <span style={{ display: 'inline-flex', alignItems: 'center', gap: '6px', color: 'var(--danger)', fontSize: '0.88rem', fontWeight: 600 }}>
                          <XCircle size={16} /> Belum Rekam Muka
                        </span>
                      )}
                    </td>

                    <td style={{ padding: '1rem' }}>
                      {voter.has_voted ? (
                        <span style={{ padding: '4px 10px', background: 'rgba(16, 185, 129, 0.12)', color: 'var(--success)', borderRadius: '6px', fontSize: '0.82rem', fontWeight: 700 }}>
                          ✓ Sudah Memilih
                        </span>
                      ) : (
                        <span style={{ padding: '4px 10px', background: 'rgba(245, 158, 11, 0.12)', color: 'var(--warning)', borderRadius: '6px', fontSize: '0.82rem', fontWeight: 600 }}>
                          Belum Memilih
                        </span>
                      )}
                    </td>

                    <td style={{ padding: '1rem', textAlign: 'center' }}>
                      <div style={{ display: 'inline-flex', gap: '6px', flexWrap: 'wrap', justifyContent: 'center' }}>
                        <button
                          onClick={() => openEditModal(voter)}
                          className="btn btn-secondary"
                          style={{ padding: '6px 10px', fontSize: '0.8rem' }}
                          title="Edit Data Pemilih"
                        >
                          <Edit size={14} /> Edit
                        </button>
                        {voter.user_id && (
                          <>
                            <button
                              onClick={() => openResetPwModal(voter)}
                              className="btn btn-secondary"
                              style={{ padding: '6px 10px', fontSize: '0.8rem' }}
                              title="Reset Kata Sandi"
                            >
                              <KeyRound size={14} /> Sandi
                            </button>
                            <button
                              onClick={() => handleResetFace(voter)}
                              className="btn btn-secondary"
                              style={{ padding: '6px 10px', fontSize: '0.8rem' }}
                              title="Reset Biometrik Wajah"
                            >
                              <RefreshCw size={14} /> Wajah
                            </button>
                          </>
                        )}
                        <button
                          onClick={() => handleDeleteVoter(voter.id, voter.full_name)}
                          className="btn"
                          style={{ padding: '6px 10px', fontSize: '0.8rem', background: 'rgba(239, 68, 68, 0.15)', color: 'var(--danger)', border: '1px solid rgba(239, 68, 68, 0.3)' }}
                          title="Hapus Pemilih"
                        >
                          <Trash2 size={14} /> Hapus
                        </button>
                      </div>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        )}
      </div>

      {/* Modal: Tambah Warga ke DPT */}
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
              maxWidth: '480px',
              padding: '2rem',
              position: 'relative',
              boxShadow: '0 10px 40px rgba(0, 0, 0, 0.6)',
            }}
          >
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '1.2rem' }}>
              <div>
                <h2 style={{ fontSize: '1.3rem', fontWeight: 700 }}>Tambah Warga ke DPT</h2>
                <p style={{ fontSize: '0.82rem', color: 'var(--text-secondary)', marginTop: '2px' }}>
                  Input data pemilih yang sah sesuai KTP Gampong
                </p>
              </div>
              <button
                onClick={() => {
                  setShowAddModal(false);
                  resetAddForm();
                }}
                style={{ background: 'none', border: 'none', color: 'var(--text-muted)', cursor: 'pointer' }}
              >
                <X size={22} />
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
                void handleCreateVoter(e);
              }}
              style={{ display: 'flex', flexDirection: 'column', gap: '1.2rem' }}
            >
              <div>
                <label style={{ display: 'block', fontSize: '0.88rem', fontWeight: 600, marginBottom: '6px' }}>
                  Nomor Induk Kependudukan (NIK) *
                </label>
                <input
                  type="text"
                  className="input-field"
                  placeholder="Contoh: 1101011504980001 (16 digit)"
                  value={nik}
                  onChange={(e) => setNik(e.target.value.replace(/\D/g, ''))}
                  maxLength={16}
                  required
                  autoFocus
                />
                <span style={{ fontSize: '0.78rem', color: 'var(--text-muted)', display: 'block', marginTop: '4px' }}>
                  {nik.length}/16 digit angka
                </span>
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.88rem', fontWeight: 600, marginBottom: '6px' }}>
                  Nama Lengkap Sesuai KTP *
                </label>
                <input
                  type="text"
                  className="input-field"
                  placeholder="Masukkan nama lengkap warga"
                  value={fullName}
                  onChange={(e) => setFullName(e.target.value)}
                  required
                />
              </div>

              <div
                style={{
                  backgroundColor: 'rgba(255, 255, 255, 0.04)',
                  border: '1px solid var(--border-color)',
                  borderRadius: '8px',
                  padding: '12px',
                  fontSize: '0.82rem',
                  color: 'var(--text-secondary)',
                  lineHeight: '1.4',
                }}
              >
                💡 <strong>Catatan:</strong> Admin tidak perlu membuat password atau meminta foto wajah warga. Warga akan membuat password akun sendiri dan merekam wajahnya saat membuka aplikasi mobile.
              </div>

              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '10px', marginTop: '0.5rem' }}>
                <button
                  type="button"
                  onClick={() => {
                    setShowAddModal(false);
                    resetAddForm();
                  }}
                  className="btn btn-secondary"
                  disabled={submitting}
                >
                  Batal
                </button>
                <button type="submit" className="btn btn-primary" disabled={submitting}>
                  {submitting ? 'Menyimpan...' : 'Simpan ke DPT'}
                </button>
              </div>
            </form>
          </div>
        </div>,
        document.body
      )}

      {/* Modal: Edit Pemilih */}
      {showEditModal && selectedVoter && createPortal(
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
              maxWidth: '460px',
              padding: '2rem',
              position: 'relative',
              boxShadow: '0 10px 40px rgba(0, 0, 0, 0.6)',
            }}
          >
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '1.2rem' }}>
              <h2 style={{ fontSize: '1.3rem', fontWeight: 700 }}>Sunting Data Pemilih</h2>
              <button
                onClick={() => setShowEditModal(false)}
                style={{ background: 'none', border: 'none', color: 'var(--text-muted)', cursor: 'pointer' }}
              >
                <X size={22} />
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
                void handleUpdateVoter(e);
              }}
              style={{ display: 'flex', flexDirection: 'column', gap: '1.2rem' }}
            >
              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '6px' }}>
                  NIK (16 Digit)
                </label>
                <input
                  type="text"
                  className="input-field"
                  value={editNik}
                  onChange={(e) => setEditNik(e.target.value.replace(/\D/g, ''))}
                  maxLength={16}
                  disabled={selectedVoter.user_id !== null}
                  required
                />
                {selectedVoter.user_id !== null && (
                  <span style={{ fontSize: '0.75rem', color: 'var(--text-muted)', display: 'block', marginTop: '4px' }}>
                    NIK terkunci karena akun mobile warga sudah diaktifkan.
                  </span>
                )}
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '6px' }}>
                  Nama Lengkap
                </label>
                <input
                  type="text"
                  className="input-field"
                  value={editFullName}
                  onChange={(e) => setEditFullName(e.target.value)}
                  required
                />
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '6px' }}>
                  Status Pemilih
                </label>
                <select
                  className="input-field"
                  value={editStatus}
                  onChange={(e) => setEditStatus(e.target.value)}
                >
                  <option value="pending">Pending (Menunggu Aktivasi)</option>
                  <option value="active">Active (Akun Aktif)</option>
                  <option value="verified" disabled={!selectedVoter.face_verified}>
                    Verified (Wajah Terverifikasi){!selectedVoter.face_verified ? ' - Belum rekam wajah' : ''}
                  </option>
                  <option value="blocked">Blocked (Diblokir)</option>
                </select>
              </div>

              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '10px', marginTop: '0.5rem' }}>
                <button
                  type="button"
                  onClick={() => setShowEditModal(false)}
                  className="btn btn-secondary"
                  disabled={submitting}
                >
                  Batal
                </button>
                <button type="submit" className="btn btn-primary" disabled={submitting}>
                  {submitting ? 'Menyimpan...' : 'Simpan Perubahan'}
                </button>
              </div>
            </form>
          </div>
        </div>,
        document.body
      )}

      {/* Modal: Reset Kata Sandi Pemilih */}
      {showResetPwModal && selectedVoter && createPortal(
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
            alignItems: 'center',
            zIndex: 99999,
            padding: '1.5rem',
            backdropFilter: 'blur(6px)',
          }}
        >
          <div className="glass-panel" style={{ width: '100%', maxWidth: '440px', padding: '2rem' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '1.2rem' }}>
              <h2 style={{ fontSize: '1.25rem', fontWeight: 700, margin: 0 }}>Reset Kata Sandi Pemilih</h2>
              <button
                onClick={() => setShowResetPwModal(false)}
                style={{ background: 'none', border: 'none', color: 'var(--text-muted)', cursor: 'pointer' }}
              >
                <X size={20} />
              </button>
            </div>
            <p style={{ fontSize: '0.86rem', color: 'var(--text-secondary)', marginBottom: '1rem' }}>
              Atur kata sandi baru sementara untuk <strong>{selectedVoter.full_name}</strong> ({selectedVoter.nik}).
            </p>
            {resetPwError && (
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
                  fontSize: '0.86rem',
                  marginBottom: '1rem',
                }}
              >
                <AlertCircle size={18} />
                <span>{resetPwError}</span>
              </div>
            )}
            <form onSubmit={(e) => void handleResetPassword(e)} style={{ display: 'flex', flexDirection: 'column', gap: '1rem' }}>
              <input
                type="text"
                className="input-field"
                placeholder="Kata sandi baru (min. 8 karakter)"
                value={newPassword}
                onChange={(e) => setNewPassword(e.target.value)}
                minLength={8}
                required
                autoFocus
              />
              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '10px' }}>
                <button type="button" onClick={() => setShowResetPwModal(false)} className="btn btn-secondary">
                  Batal
                </button>
                <button type="submit" className="btn btn-primary" disabled={submitting}>
                  {submitting ? 'Menyimpan...' : 'Simpan Sandi Baru'}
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

export default Voters;
