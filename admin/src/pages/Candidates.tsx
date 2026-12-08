import React, { useState, useEffect, useCallback, useMemo } from 'react';
import { createPortal } from 'react-dom';
import { UserCircle, Plus, Edit, Trash2, X, RefreshCw, AlertCircle, Share2, Copy, Check, MessageSquare, Upload, Image as ImageIcon, Filter, Calendar } from 'lucide-react';
import api from '../services/api';
import { BallotScanLoader } from '../components/BallotLoader';

interface Candidate {
  id: number;
  election_id: number;
  candidate_number: number;
  name: string;
  vision: string | null;
  mission: string | null;
  photo: string | null;
  status: string;
}

interface Election {
  id: number;
  name: string;
  status?: string;
}

const Candidates: React.FC = () => {
  const [candidates, setCandidates] = useState<Candidate[]>([]);
  const [elections, setElections] = useState<Election[]>([]);
  const [selectedElectionId, setSelectedElectionId] = useState<number | ''>('');
  const [searchQuery, setSearchQuery] = useState('');
  const [loading, setLoading] = useState(true);

  // Modals state
  const [showAddModal, setShowAddModal] = useState(false);
  const [showEditModal, setShowEditModal] = useState(false);
  const [showShareModal, setShowShareModal] = useState(false);

  // Selected candidate for Edit or Share
  const [selectedCandidate, setSelectedCandidate] = useState<Candidate | null>(null);
  const [copiedLink, setCopiedLink] = useState(false);
  // Link publik dibuat oleh backend (token HMAC), bukan disusun dari ID saja.
  const [shareLink, setShareLink] = useState('');
  const [shareLoading, setShareLoading] = useState(false);
  const [shareError, setShareError] = useState<string | null>(null);

  // Add form state
  const [electionId, setElectionId] = useState<number | ''>('');
  const [candidateNumber, setCandidateNumber] = useState<number | ''>('');
  const [name, setName] = useState('');
  const [vision, setVision] = useState('');
  const [mission, setMission] = useState('');
  const [photoBase64, setPhotoBase64] = useState<string | null>(null);
  const [formError, setFormError] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  // Edit form state
  const [editNumber, setEditNumber] = useState<number | ''>('');
  const [editName, setEditName] = useState('');
  const [editVision, setEditVision] = useState('');
  const [editMission, setEditMission] = useState('');
  const [editStatus, setEditStatus] = useState('active');
  const [editPhotoBase64, setEditPhotoBase64] = useState<string | null>(null);
  const [editError, setEditError] = useState<string | null>(null);

  const electionMap = useMemo(
    () => new Map<number, Election>(elections.map((el) => [el.id, el])),
    [elections]
  );

  const getElectionName = (id: number) => electionMap.get(id)?.name || `Sesi #${id}`;
  const getElectionStatus = (id: number) => electionMap.get(id)?.status || '';

  const getNextCandidateNumber = (targetElectionId: number | '') => {
    if (!targetElectionId) return 1;
    const inEl = candidates.filter((c) => c.election_id === Number(targetElectionId));
    const maxNum = inEl.reduce((max, c) => Math.max(max, c.candidate_number), 0);
    return maxNum + 1;
  };

  const filteredCandidates = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return candidates.filter((c) => {
      if (selectedElectionId !== '' && c.election_id !== Number(selectedElectionId)) {
        return false;
      }
      if (!q) return true;
      return (
        c.name.toLowerCase().includes(q) ||
        (c.vision || '').toLowerCase().includes(q) ||
        String(c.candidate_number).includes(q) ||
        getElectionName(c.election_id).toLowerCase().includes(q)
      );
    });
  }, [candidates, selectedElectionId, searchQuery, electionMap]);

  const fetchData = useCallback(async (isInitial = false) => {
    if (isInitial) setLoading(true);
    try {
      const [candRes, elecRes] = await Promise.all([
        api.get('/candidates/', { params: { limit: 500 } }),
        api.get('/elections/'),
      ]);
      setCandidates(candRes.data);
      setElections(elecRes.data);
      if (elecRes.data.length > 0) {
        setElectionId((prev) => (prev === '' ? elecRes.data[0].id : prev));
      }
    } catch (error) {
      console.error('Error fetching data:', error);
    } finally {
      if (isInitial) setLoading(false);
    }
  }, []);

  useEffect(() => {
    void fetchData(true);
  }, [fetchData]);

  const handleFileUpload = (e: React.ChangeEvent<HTMLInputElement>, isEdit = false) => {
    const file = e.target.files?.[0];
    if (file) {
      if (file.size > 5 * 1024 * 1024) {
        alert('Ukuran foto maksimal 5 MB.');
        return;
      }
      const reader = new FileReader();
      reader.onloadend = () => {
        if (isEdit) {
          setEditPhotoBase64(reader.result as string);
        } else {
          setPhotoBase64(reader.result as string);
        }
      };
      reader.readAsDataURL(file);
    }
  };

  const openAddModal = () => {
    resetAddForm();
    const activeElId = selectedElectionId || electionId || (elections.length > 0 ? elections[0].id : '');
    if (activeElId) {
      setElectionId(Number(activeElId));
      setCandidateNumber(getNextCandidateNumber(Number(activeElId)));
    } else {
      setCandidateNumber(1);
    }
    setShowAddModal(true);
  };

  const handleCreateCandidate = async (e?: React.FormEvent) => {
    if (e) {
      e.preventDefault();
      e.stopPropagation();
    }
    if (!electionId) {
      setFormError('Pilih sesi pemilihan terlebih dahulu.');
      return;
    }
    if (!candidateNumber || Number(candidateNumber) <= 0) {
      setFormError('Nomor urut kandidat wajib diisi angka.');
      return;
    }
    if (!name.trim()) {
      setFormError('Nama lengkap kandidat wajib diisi.');
      return;
    }

    setSubmitting(true);
    setFormError(null);

    try {
      const response = await api.post('/candidates/', {
        election_id: Number(electionId),
        candidate_number: Number(candidateNumber),
        name: name.trim(),
        vision: vision.trim() || null,
        mission: mission.trim() || null,
        photo: photoBase64,
        status: 'active',
      });

      setShowAddModal(false);
      resetAddForm();
      await fetchData(false);

      // Otomatis tampilkan link khusus (dengan token) untuk kandidat baru.
      await openShareModal(response.data);
    } catch (err: any) {
      console.error('Create candidate error:', err);
      const detail = err.response?.data?.detail;
      setFormError(detail || 'Gagal menambahkan kandidat. Periksa kembali koneksi.');
    } finally {
      setSubmitting(false);
    }
  };

  const resetAddForm = () => {
    setCandidateNumber('');
    setName('');
    setVision('');
    setMission('');
    setPhotoBase64(null);
    setFormError(null);
  };

  const openEditModal = (c: Candidate) => {
    setSelectedCandidate(c);
    setEditNumber(c.candidate_number);
    setEditName(c.name);
    setEditVision(c.vision || '');
    setEditMission(c.mission || '');
    setEditStatus(c.status);
    setEditPhotoBase64(c.photo || null);
    setEditError(null);
    setShowEditModal(true);
  };

  const openShareModal = async (c: Candidate) => {
    setSelectedCandidate(c);
    setCopiedLink(false);
    setShareLink('');
    setShareError(null);
    setShowShareModal(true);
    setShareLoading(true);

    try {
      const res = await api.get(`/candidates/${c.id}/public-link`);
      setShareLink(`${window.location.origin}${res.data.path}`);
    } catch (err: any) {
      setShareError(err.response?.data?.detail || 'Gagal membuat link khusus kandidat.');
    } finally {
      setShareLoading(false);
    }
  };

  const handleCopyLink = () => {
    if (!shareLink) return;
    navigator.clipboard.writeText(shareLink);
    setCopiedLink(true);
    setTimeout(() => setCopiedLink(false), 2500);
  };

  const handleShareWhatsApp = (cand: Candidate) => {
    if (!shareLink) return;
    const url = shareLink;
    const sessionLabel = getElectionName(cand.election_id);
    const text = encodeURIComponent(
      `Assalamu'alaikum wr. wb. Bapak/Ibu ${cand.name},\n\nBerikut adalah link resmi untuk melengkapi pas foto profil, visi, dan misi Anda sebagai Calon Geuchik pada sesi "${sessionLabel}" (Nomor Urut ${cand.candidate_number}):\n${url}\n\nMohon dilengkapi melalui browser HP/laptop Anda. Terima kasih.\n- Panitia Pemilihan Geuchik`
    );
    window.open(`https://wa.me/?text=${text}`, '_blank');
  };

  const handleUpdateCandidate = async (e?: React.FormEvent) => {
    if (e) {
      e.preventDefault();
      e.stopPropagation();
    }
    if (!selectedCandidate) return;
    if (!editNumber || Number(editNumber) < 1) {
      setEditError('Nomor urut kandidat minimal 1.');
      return;
    }
    if (!editName.trim()) {
      setEditError('Nama kandidat wajib diisi.');
      return;
    }
    setSubmitting(true);
    setEditError(null);

    try {
      await api.put(`/candidates/${selectedCandidate.id}`, {
        candidate_number: Number(editNumber),
        name: editName.trim(),
        vision: editVision.trim() || null,
        mission: editMission.trim() || null,
        photo: editPhotoBase64,
        status: editStatus,
      });

      setShowEditModal(false);
      await fetchData(false);
    } catch (err: any) {
      setEditError(err.response?.data?.detail || 'Gagal memperbarui data kandidat.');
    } finally {
      setSubmitting(false);
    }
  };

  const handleDeleteCandidate = async (id: number, candidateName: string) => {
    if (window.confirm(`Yakin ingin menghapus kandidat "${candidateName}"?`)) {
      try {
        await api.delete(`/candidates/${id}`);
        fetchData();
      } catch (err: any) {
        alert(err.response?.data?.detail || 'Gagal menghapus kandidat.');
      }
    }
  };

  return (
    <div className="animate-fade-in">
      {/* Top Header */}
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
          <h1 style={{ fontSize: '2rem', marginBottom: '0.2rem' }}>Kandidat Geuchik</h1>
          <p style={{ color: 'var(--text-secondary)' }}>
            Kelola data calon Kepala Desa. Anda dapat mengisi sendiri atau membagikan link unik per kandidat
          </p>
        </div>

        <div style={{ display: 'flex', gap: '10px', flexWrap: 'wrap' }}>
          <button onClick={() => fetchData(false)} className="btn btn-secondary" title="Segarkan Data">
            <RefreshCw size={18} />
          </button>

          <button onClick={openAddModal} className="btn btn-primary">
            <Plus size={18} /> + Tambah Kandidat
          </button>
        </div>
      </header>

      {/* Filter Bar Sesi Pemilihan & Pencarian */}
      <div
        className="glass-panel"
        style={{
          marginBottom: '1.5rem',
          padding: '0.9rem 1.1rem',
          display: 'flex',
          gap: '0.9rem',
          flexWrap: 'wrap',
          alignItems: 'center',
          justifyContent: 'space-between',
        }}
      >
        <div style={{ display: 'flex', gap: '0.85rem', flexWrap: 'wrap', alignItems: 'center', flex: '1 1 520px' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '8px', flex: '0 1 320px', minWidth: '240px' }}>
            <Filter size={17} style={{ color: 'var(--accent-primary)', flexShrink: 0 }} />
            <select
              className="input-field"
              value={selectedElectionId}
              onChange={(e) => setSelectedElectionId(e.target.value ? Number(e.target.value) : '')}
              aria-label="Filter Kandidat per Sesi Pemilihan"
              style={{ width: '100%' }}
            >
              <option value="">Semua Sesi Pemilihan ({candidates.length} kandidat)</option>
              {elections.map((el) => {
                const count = candidates.filter((c) => c.election_id === el.id).length;
                const statusTag = el.status ? ` (${el.status.toUpperCase()})` : '';
                return (
                  <option key={el.id} value={el.id}>
                    {el.name}{statusTag} — {count} kandidat
                  </option>
                );
              })}
            </select>
          </div>

          <input
            type="text"
            className="input-field"
            placeholder="Cari nama kandidat, nomor urut, atau visi..."
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            style={{ flex: '1 1 220px', maxWidth: '340px' }}
          />
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: '10px', fontSize: '0.84rem', color: 'var(--text-secondary)' }}>
          <span>
            Menampilkan <strong>{filteredCandidates.length}</strong> dari <strong>{candidates.length}</strong> kandidat
          </span>
          {(selectedElectionId !== '' || searchQuery.trim() !== '') && (
            <button
              type="button"
              className="btn btn-secondary"
              style={{ padding: '6px 10px', fontSize: '0.78rem' }}
              onClick={() => {
                setSelectedElectionId('');
                setSearchQuery('');
              }}
            >
              Reset Filter
            </button>
          )}
        </div>
      </div>

      {loading ? (
        <div className="glass-panel" style={{ display: 'flex', justifyContent: 'center', padding: '3.5rem 1rem' }}>
          <BallotScanLoader size={175} message="Memuat data kandidat" />
        </div>
      ) : (
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(330px, 1fr))', gap: '1.5rem' }}>
          {filteredCandidates.length === 0 ? (
            <div style={{ gridColumn: '1 / -1', padding: '3.5rem 2rem', textAlign: 'center', color: 'var(--text-muted)' }} className="glass-panel">
              <UserCircle size={48} style={{ opacity: 0.3, marginBottom: '1rem' }} />
              <h3 style={{ fontSize: '1.2rem', marginBottom: '0.5rem', color: 'var(--text-primary)' }}>
                {candidates.length > 0 ? 'Tidak Ada Kandidat pada Filter Ini' : 'Belum Ada Calon Kandidat'}
              </h3>
              <p style={{ fontSize: '0.9rem', marginBottom: '1.5rem', color: 'var(--text-secondary)' }}>
                {candidates.length > 0
                  ? 'Belum ada kandidat yang terdaftar pada sesi pemilihan atau kata kunci pencarian tersebut.'
                  : 'Klik tombol "+ Tambah Kandidat" untuk mendaftarkan kandidat pertama. Setelah dibuat, Anda dapat membagikan link khusus per kandidat ke calon yang bersangkutan.'}
              </p>
              <div style={{ display: 'flex', gap: '10px', justifyContent: 'center', flexWrap: 'wrap' }}>
                {candidates.length > 0 && (
                  <button
                    onClick={() => {
                      setSelectedElectionId('');
                      setSearchQuery('');
                    }}
                    className="btn btn-secondary"
                  >
                    Tampilkan Semua Sesi
                  </button>
                )}
                <button onClick={openAddModal} className="btn btn-primary">
                  <Plus size={18} /> Tambah Kandidat Sekarang
                </button>
              </div>
            </div>
          ) : (
            filteredCandidates.map((candidate) => (
              <div
                key={candidate.id}
                className="glass-panel"
                style={{
                  padding: '1.5rem',
                  display: 'flex',
                  flexDirection: 'column',
                  gap: '1rem',
                  position: 'relative',
                  overflow: 'hidden',
                }}
              >
                <div
                  style={{
                    position: 'absolute',
                    top: -20,
                    right: -20,
                    width: '100px',
                    height: '100px',
                    background: 'var(--accent-primary)',
                    filter: 'blur(40px)',
                    opacity: 0.15,
                    borderRadius: '50%',
                    pointerEvents: 'none',
                  }}
                />

                {/* Badge Sesi Pemilihan */}
                <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: '8px' }}>
                  <span
                    style={{
                      display: 'inline-flex',
                      alignItems: 'center',
                      gap: '6px',
                      fontSize: '0.74rem',
                      fontWeight: 700,
                      color: 'var(--text-primary)',
                      backgroundColor: 'var(--bg-hover)',
                      border: '1px solid var(--border-color)',
                      padding: '4px 10px',
                      borderRadius: '999px',
                      maxWidth: '100%',
                      overflow: 'hidden',
                      textOverflow: 'ellipsis',
                      whiteSpace: 'nowrap',
                    }}
                    title={`Sesi Pemilihan: ${getElectionName(candidate.election_id)}`}
                  >
                    <Calendar size={12} style={{ color: 'var(--accent-primary)', flexShrink: 0 }} />
                    <span style={{ overflow: 'hidden', textOverflow: 'ellipsis' }}>
                      Sesi: {getElectionName(candidate.election_id)}
                    </span>
                  </span>
                  {getElectionStatus(candidate.election_id) && (
                    <span
                      style={{
                        fontSize: '0.66rem',
                        fontWeight: 700,
                        textTransform: 'uppercase',
                        padding: '3px 7px',
                        borderRadius: '6px',
                        backgroundColor:
                          getElectionStatus(candidate.election_id) === 'active'
                            ? 'rgba(16, 185, 129, 0.14)'
                            : 'rgba(148, 163, 184, 0.16)',
                        color:
                          getElectionStatus(candidate.election_id) === 'active'
                            ? '#10b981'
                            : 'var(--text-secondary)',
                        flexShrink: 0,
                      }}
                    >
                      {getElectionStatus(candidate.election_id)}
                    </span>
                  )}
                </div>

                <div style={{ display: 'flex', gap: '1rem', alignItems: 'center' }}>
                  <div
                    style={{
                      width: '68px',
                      height: '68px',
                      borderRadius: '14px',
                      background: 'var(--bg-hover)',
                      display: 'flex',
                      alignItems: 'center',
                      justifyContent: 'center',
                      overflow: 'hidden',
                      flexShrink: 0,
                      border: '1px solid var(--border-color)',
                      boxShadow: '0 4px 12px rgba(0,0,0,0.1)',
                    }}
                  >
                    {candidate.photo ? (
                      <img src={candidate.photo} alt={candidate.name} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                    ) : (
                      <UserCircle size={44} style={{ color: 'var(--text-muted)' }} />
                    )}
                  </div>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontSize: '0.78rem', color: 'var(--accent-primary)', fontWeight: 700, letterSpacing: '0.8px' }}>
                      NOMOR URUT {candidate.candidate_number}
                    </div>
                    <h3 style={{ fontSize: '1.2rem', margin: '2px 0 0 0', fontWeight: 600, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                      {candidate.name}
                    </h3>
                    <div style={{ display: 'flex', gap: '6px', marginTop: '4px' }}>
                      {!candidate.photo && (
                        <span style={{ fontSize: '0.7rem', color: 'var(--warning)', background: 'rgba(245, 158, 11, 0.12)', padding: '2px 6px', borderRadius: '4px' }}>
                          Foto belum ada
                        </span>
                      )}
                      {!candidate.vision && (
                        <span style={{ fontSize: '0.7rem', color: 'var(--text-muted)', background: 'var(--bg-hover)', padding: '2px 6px', borderRadius: '4px' }}>
                          Visi belum diisi
                        </span>
                      )}
                    </div>
                  </div>
                </div>

                <div style={{ marginTop: '0.2rem' }}>
                  <div style={{ fontSize: '0.8rem', color: 'var(--text-secondary)', fontWeight: 600, marginBottom: '2px' }}>Visi:</div>
                  <p
                    style={{
                      fontSize: '0.88rem',
                      lineHeight: 1.4,
                      color: 'var(--text-primary)',
                      display: '-webkit-box',
                      WebkitLineClamp: 2,
                      WebkitBoxOrient: 'vertical',
                      overflow: 'hidden',
                    }}
                  >
                    {candidate.vision || 'Belum ada visi terlampir.'}
                  </p>
                </div>

                {/* Per-Candidate Action Buttons (Card Actions) */}
                <div
                  style={{
                    marginTop: 'auto',
                    paddingTop: '1rem',
                    borderTop: '1px solid var(--border-color)',
                    display: 'flex',
                    flexDirection: 'column',
                    gap: '10px',
                  }}
                >
                  {/* Share Link per Candidate Button */}
                  <button
                    onClick={() => openShareModal(candidate)}
                    className="btn btn-secondary"
                    style={{
                      width: '100%',
                      padding: '8px 12px',
                      fontSize: '0.85rem',
                      display: 'flex',
                      alignItems: 'center',
                      justifyContent: 'center',
                      gap: '8px',
                      borderColor: 'var(--accent-glow-subtle)',
                      background: 'var(--accent-bg-subtle)',
                      color: 'var(--accent-primary)',
                      fontWeight: 600,
                    }}
                  >
                    <Share2 size={15} /> Bagikan Link Khusus Kandidat
                  </button>

                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                    <span
                      style={{
                        fontSize: '0.75rem',
                        textTransform: 'uppercase',
                        padding: '3px 8px',
                        borderRadius: '4px',
                        background: 'var(--bg-hover)',
                        color: 'var(--text-secondary)',
                        fontWeight: 600,
                      }}
                    >
                      {candidate.status}
                    </span>

                    <div style={{ display: 'flex', gap: '8px' }}>
                      <button onClick={() => openEditModal(candidate)} className="btn btn-secondary" style={{ padding: '6px 12px', fontSize: '0.82rem' }}>
                        <Edit size={14} /> Edit
                      </button>
                      <button
                        onClick={() => handleDeleteCandidate(candidate.id, candidate.name)}
                        className="btn"
                        style={{
                          padding: '6px 12px',
                          fontSize: '0.82rem',
                          background: 'rgba(239, 68, 68, 0.15)',
                          color: 'var(--danger)',
                          border: '1px solid rgba(239, 68, 68, 0.3)',
                        }}
                      >
                        <Trash2 size={14} /> Hapus
                      </button>
                    </div>
                  </div>
                </div>
              </div>
            ))
          )}
        </div>
      )}

      {/* Modal: Bagikan Link Khusus Per Kandidat */}
      {showShareModal && selectedCandidate && createPortal(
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
          <div
            className="glass-panel animate-fade-in"
            style={{
              width: '100%',
              maxWidth: '520px',
              padding: '2rem',
              position: 'relative',
              margin: 'auto 0',
              boxShadow: '0 10px 40px rgba(0, 0, 0, 0.6)',
            }}
          >
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '1.2rem' }}>
              <div>
                <h2 style={{ fontSize: '1.35rem', fontWeight: 700, margin: 0 }}>Bagikan Link Calon Geuchik</h2>
                <p style={{ fontSize: '0.82rem', color: 'var(--text-secondary)', margin: '4px 0 0 0' }}>
                  Link pengisian mandiri khusus untuk kandidat ini
                </p>
              </div>
              <button
                onClick={() => setShowShareModal(false)}
                style={{ background: 'none', border: 'none', color: 'var(--text-muted)', cursor: 'pointer', padding: '4px' }}
              >
                <X size={22} />
              </button>
            </div>

            <div
              style={{
                display: 'flex',
                alignItems: 'center',
                gap: '12px',
                padding: '12px 14px',
                borderRadius: '12px',
                backgroundColor: 'var(--bg-secondary)',
                border: '1px solid var(--border-color)',
                marginBottom: '1.5rem',
              }}
            >
              <div
                style={{
                  width: '42px',
                  height: '42px',
                  borderRadius: '10px',
                  background: 'var(--accent-primary)',
                  color: '#ffffff',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  fontWeight: 800,
                  fontSize: '1.1rem',
                  flexShrink: 0,
                }}
              >
                {selectedCandidate.candidate_number}
              </div>
              <div>
                <div style={{ fontWeight: 700, fontSize: '1.05rem', color: 'var(--text-primary)' }}>
                  {selectedCandidate.name}
                </div>
                <div style={{ fontSize: '0.8rem', color: 'var(--text-secondary)' }}>
                  Kandidat Nomor Urut {selectedCandidate.candidate_number} &bull; Sesi: {getElectionName(selectedCandidate.election_id)}
                </div>
              </div>
            </div>

            <p style={{ fontSize: '0.88rem', color: 'var(--text-secondary)', lineHeight: 1.5, marginBottom: '1rem' }}>
              Kirimkan link ini ke calon Geuchik. Melalui link ini, calon dapat <strong>mengunggah pas foto resmi</strong>, menyunting nama lengkap, dan menuliskan <strong>visi serta misi</strong> mereka secara mandiri tanpa login panitia.
            </p>

            {shareError && (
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
                  marginBottom: '1.2rem',
                }}
              >
                <AlertCircle size={18} style={{ flexShrink: 0 }} />
                <span>{shareError}</span>
              </div>
            )}

            <div style={{ marginBottom: '1.5rem' }}>
              <label style={{ display: 'block', fontSize: '0.82rem', fontWeight: 600, color: 'var(--text-secondary)', marginBottom: '6px' }}>
                Link Khusus Kandidat Ini:
              </label>
              <div style={{ display: 'flex', gap: '8px' }}>
                <input
                  type="text"
                  readOnly
                  value={shareLoading ? 'Membuat link aman...' : shareLink}
                  className="input-field"
                  style={{ fontSize: '0.85rem', color: 'var(--text-primary)', backgroundColor: 'var(--bg-secondary)', fontFamily: 'monospace' }}
                />
                <button
                  type="button"
                  onClick={handleCopyLink}
                  className="btn btn-primary"
                  disabled={shareLoading || !shareLink}
                  style={{ flexShrink: 0, padding: '10px 16px' }}
                >
                  {copiedLink ? (
                    <>
                      <Check size={16} /> Tersalin!
                    </>
                  ) : (
                    <>
                      <Copy size={16} /> Salin Link
                    </>
                  )}
                </button>
              </div>
              {shareLink && (window.location.hostname === 'localhost' || window.location.hostname === '127.0.0.1') && (
                <div
                  style={{
                    marginTop: '8px',
                    padding: '8px 10px',
                    borderRadius: '8px',
                    backgroundColor: 'rgba(245, 158, 11, 0.12)',
                    border: '1px solid rgba(245, 158, 11, 0.35)',
                    fontSize: '0.78rem',
                    color: 'var(--warning)',
                    lineHeight: 1.4,
                  }}
                >
                  Info: Anda sedang membuka Admin via <code>{window.location.hostname}</code>. Agar link bisa dibuka dari HP calon lewat Wi-Fi, buka panel Admin memakai IP LAN PC ini (mis. <code>http://192.168.x.x:5173</code>) sebelum menyalin link.
                </div>
              )}
            </div>

            <div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
              <button
                type="button"
                onClick={() => handleShareWhatsApp(selectedCandidate)}
                className="btn"
                disabled={shareLoading || !shareLink}
                style={{
                  width: '100%',
                  padding: '12px',
                  backgroundColor: '#25D366',
                  color: '#ffffff',
                  fontWeight: 700,
                  fontSize: '0.95rem',
                  gap: '8px',
                  opacity: shareLoading || !shareLink ? 0.6 : 1,
                }}
              >
                <MessageSquare size={18} /> Kirim via WhatsApp ke Calon Geuchik
              </button>

              <button
                type="button"
                onClick={() => setShowShareModal(false)}
                className="btn btn-secondary"
                style={{ width: '100%', padding: '10px' }}
              >
                Tutup
              </button>
            </div>
          </div>
        </div>,
        document.body
      )}

      {/* Modal: Tambah Kandidat (Fixed top-cutoff positioning & Fullscreen Portal) */}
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
          <div
            className="glass-panel"
            style={{
              width: '100%',
              maxWidth: '540px',
              padding: '2rem',
              position: 'relative',
              margin: 'auto 0',
              boxShadow: '0 10px 40px rgba(0, 0, 0, 0.6)',
            }}
          >
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '1.2rem' }}>
              <div>
                <h2 style={{ fontSize: '1.35rem', fontWeight: 700, margin: 0 }}>Tambah Calon Kandidat</h2>
                <p style={{ fontSize: '0.82rem', color: 'var(--text-secondary)', margin: '4px 0 0 0' }}>
                  Buat slot kandidat baru untuk sesi pemilihan
                </p>
              </div>
              <button
                onClick={() => setShowAddModal(false)}
                style={{ background: 'none', border: 'none', color: 'var(--text-muted)', cursor: 'pointer', padding: '4px' }}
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

            <div
              style={{
                padding: '10px 14px',
                borderRadius: '8px',
                backgroundColor: 'var(--accent-bg-subtle)',
                border: '1px solid var(--accent-glow-subtle)',
                fontSize: '0.82rem',
                color: 'var(--text-secondary)',
                marginBottom: '1.2rem',
              }}
            >
              💡 <strong>Tips:</strong> Anda cukup mengisi Nomor Urut & Nama. Setelah disimpan, Anda dapat mengklik tombol <strong>"Bagikan Link"</strong> di kartu kandidat agar calon Geuchik dapat melengkapi foto dan visi misinya sendiri!
            </div>

            <form
              onSubmit={(e) => {
                e.preventDefault();
                e.stopPropagation();
                void handleCreateCandidate(e);
              }}
              style={{ display: 'flex', flexDirection: 'column', gap: '1rem' }}
            >
              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>
                  Pilih Sesi Pemilihan *
                </label>
                <select
                  className="input-field"
                  value={electionId}
                  onChange={(e) => {
                    const nextElId = Number(e.target.value);
                    setElectionId(nextElId);
                    setCandidateNumber(getNextCandidateNumber(nextElId));
                  }}
                  required
                  style={{ backgroundColor: 'var(--input-bg)' }}
                >
                  {elections.map((el) => (
                    <option key={el.id} value={el.id}>
                      {el.name}{el.status ? ` (${el.status.toUpperCase()})` : ''}
                    </option>
                  ))}
                </select>
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '120px 1fr', gap: '1rem' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>
                    Nomor Urut *
                  </label>
                  <input
                    type="number"
                    className="input-field"
                    placeholder="1"
                    min="1"
                    value={candidateNumber}
                    onChange={(e) => setCandidateNumber(e.target.value === '' ? '' : Number(e.target.value))}
                    required
                  />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>
                    Nama Kandidat *
                  </label>
                  <input
                    type="text"
                    className="input-field"
                    placeholder="Nama lengkap kandidat"
                    value={name}
                    onChange={(e) => setName(e.target.value)}
                    required
                  />
                </div>
              </div>

              {/* Upload Foto Profil (Direct File Upload) */}
              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>
                  Pas Foto Calon Geuchik (Opsional - Bisa diisi oleh calon)
                </label>
                <div
                  style={{
                    border: '2px dashed var(--border-color)',
                    borderRadius: '12px',
                    padding: '1.2rem',
                    textAlign: 'center',
                    background: 'var(--bg-secondary)',
                  }}
                >
                  {photoBase64 ? (
                    <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: '1rem' }}>
                      <img
                        src={photoBase64}
                        alt="Preview"
                        style={{
                          width: '80px',
                          height: '80px',
                          objectFit: 'cover',
                          borderRadius: '12px',
                          border: '2px solid var(--accent-primary)',
                        }}
                      />
                      <div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}>
                        <label className="btn btn-secondary" style={{ padding: '6px 12px', fontSize: '0.8rem', cursor: 'pointer' }}>
                          <Upload size={14} /> Ganti Foto
                          <input type="file" accept="image/*" onChange={(e) => handleFileUpload(e, false)} style={{ display: 'none' }} />
                        </label>
                        <button
                          type="button"
                          onClick={() => setPhotoBase64(null)}
                          className="btn btn-secondary"
                          style={{ padding: '4px 10px', fontSize: '0.78rem', color: 'var(--danger)' }}
                        >
                          Hapus Foto
                        </button>
                      </div>
                    </div>
                  ) : (
                    <div>
                      <div style={{ color: 'var(--accent-primary)', marginBottom: '6px' }}>
                        <ImageIcon size={26} />
                      </div>
                      <div style={{ fontSize: '0.85rem', fontWeight: 600, marginBottom: '2px' }}>Pilih file pas foto kandidat</div>
                      <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)', marginBottom: '8px' }}>PNG, JPG, JPEG (Maks. 5MB)</div>
                      <label className="btn btn-secondary" style={{ padding: '6px 14px', fontSize: '0.82rem', cursor: 'pointer' }}>
                        <Upload size={14} /> Upload Gambar
                        <input type="file" accept="image/*" onChange={(e) => handleFileUpload(e, false)} style={{ display: 'none' }} />
                      </label>
                    </div>
                  )}
                </div>
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>
                  Visi (Opsional - Bisa diisi oleh calon)
                </label>
                <textarea
                  className="input-field"
                  rows={2}
                  placeholder="Visi utama kandidat"
                  value={vision}
                  onChange={(e) => setVision(e.target.value)}
                  style={{ resize: 'vertical' }}
                />
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>
                  Misi (Opsional - Bisa diisi oleh calon)
                </label>
                <textarea
                  className="input-field"
                  rows={3}
                  placeholder="Misi dan program kerja kandidat"
                  value={mission}
                  onChange={(e) => setMission(e.target.value)}
                  style={{ resize: 'vertical' }}
                />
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
                  {submitting ? 'Menyimpan...' : 'Simpan & Dapatkan Link'}
                </button>
              </div>
            </form>
          </div>
        </div>,
        document.body
      )}

      {/* Modal: Edit Data Kandidat (Fixed top-cutoff positioning & Fullscreen Portal) */}
      {showEditModal && selectedCandidate && createPortal(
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
          <div
            className="glass-panel"
            style={{
              width: '100%',
              maxWidth: '540px',
              padding: '2rem',
              position: 'relative',
              margin: 'auto 0',
              boxShadow: '0 10px 40px rgba(0, 0, 0, 0.6)',
            }}
          >
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '1.2rem' }}>
              <div>
                <h2 style={{ fontSize: '1.35rem', fontWeight: 700, margin: 0 }}>Edit Data Kandidat</h2>
                <p style={{ fontSize: '0.82rem', color: 'var(--text-secondary)', margin: '4px 0 0 0' }}>
                  Sesi: <strong>{getElectionName(selectedCandidate.election_id)}</strong>
                </p>
              </div>
              <button
                onClick={() => setShowEditModal(false)}
                style={{ background: 'none', border: 'none', color: 'var(--text-muted)', cursor: 'pointer', padding: '4px' }}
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
                e.stopPropagation();
                void handleUpdateCandidate(e);
              }}
              style={{ display: 'flex', flexDirection: 'column', gap: '1rem' }}
            >
              <div style={{ display: 'grid', gridTemplateColumns: '120px 1fr', gap: '1rem' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Nomor Urut</label>
                  <input
                    type="number"
                    className="input-field"
                    value={editNumber}
                    onChange={(e) => setEditNumber(e.target.value === '' ? '' : Number(e.target.value))}
                    required
                  />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Nama Lengkap</label>
                  <input
                    type="text"
                    className="input-field"
                    value={editName}
                    onChange={(e) => setEditName(e.target.value)}
                    required
                  />
                </div>
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Status Kandidat</label>
                <select
                  className="input-field"
                  value={editStatus}
                  onChange={(e) => setEditStatus(e.target.value)}
                  style={{ backgroundColor: 'var(--input-bg)' }}
                >
                  <option value="active">Active (Aktif Berkompetisi)</option>
                  <option value="inactive">Inactive (Non-aktif/Gugur)</option>
                </select>
              </div>

              {/* Upload Foto Profil Edit */}
              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>
                  Foto Profil Calon Geuchik
                </label>
                <div
                  style={{
                    border: '2px dashed var(--border-color)',
                    borderRadius: '12px',
                    padding: '1.2rem',
                    textAlign: 'center',
                    background: 'var(--bg-secondary)',
                  }}
                >
                  {editPhotoBase64 ? (
                    <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: '1rem' }}>
                      <img
                        src={editPhotoBase64}
                        alt="Preview"
                        style={{
                          width: '80px',
                          height: '80px',
                          objectFit: 'cover',
                          borderRadius: '12px',
                          border: '2px solid var(--accent-primary)',
                        }}
                      />
                      <div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}>
                        <label className="btn btn-secondary" style={{ padding: '6px 12px', fontSize: '0.8rem', cursor: 'pointer' }}>
                          <Upload size={14} /> Ganti Foto
                          <input type="file" accept="image/*" onChange={(e) => handleFileUpload(e, true)} style={{ display: 'none' }} />
                        </label>
                        <button
                          type="button"
                          onClick={() => setEditPhotoBase64(null)}
                          className="btn btn-secondary"
                          style={{ padding: '4px 10px', fontSize: '0.78rem', color: 'var(--danger)' }}
                        >
                          Hapus Foto
                        </button>
                      </div>
                    </div>
                  ) : (
                    <div>
                      <div style={{ color: 'var(--accent-primary)', marginBottom: '6px' }}>
                        <ImageIcon size={26} />
                      </div>
                      <div style={{ fontSize: '0.85rem', fontWeight: 600, marginBottom: '2px' }}>Belum ada foto profil</div>
                      <label className="btn btn-secondary" style={{ padding: '6px 14px', fontSize: '0.82rem', cursor: 'pointer', marginTop: '6px' }}>
                        <Upload size={14} /> Upload Gambar
                        <input type="file" accept="image/*" onChange={(e) => handleFileUpload(e, true)} style={{ display: 'none' }} />
                      </label>
                    </div>
                  )}
                </div>
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Visi</label>
                <textarea
                  className="input-field"
                  rows={2}
                  value={editVision}
                  onChange={(e) => setEditVision(e.target.value)}
                />
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, marginBottom: '4px' }}>Misi</label>
                <textarea
                  className="input-field"
                  rows={3}
                  value={editMission}
                  onChange={(e) => setEditMission(e.target.value)}
                />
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
                  {submitting ? 'Menyimpan...' : 'Perbarui Data'}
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

export default Candidates;
