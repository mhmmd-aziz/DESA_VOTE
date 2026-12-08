import React, { useState, useEffect } from 'react';
import { useParams, useSearchParams, Link } from 'react-router-dom';
import { Upload, CheckCircle, AlertCircle, ArrowLeft, Image as ImageIcon, User } from 'lucide-react';
import api from '../services/api';

interface CandidateDetail {
  id: number;
  election_id: number;
  election_name: string;
  candidate_number: number;
  name: string;
  vision: string | null;
  mission: string | null;
  photo: string | null;
  status: string;
}

const PublicCandidateRegister: React.FC = () => {
  const { id: paramId } = useParams<{ id: string }>();
  const [searchParams] = useSearchParams();
  const candidateId = paramId || searchParams.get('id');
  const token = searchParams.get('token') || '';

  const [candidate, setCandidate] = useState<CandidateDetail | null>(null);
  const [name, setName] = useState('');
  const [vision, setVision] = useState('');
  const [mission, setMission] = useState('');
  const [photoBase64, setPhotoBase64] = useState<string | null>(null);

  const [loading, setLoading] = useState(Boolean(candidateId && token));
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(
    candidateId && token
      ? null
      : 'Link tidak valid atau tidak lengkap. Minta ulang link kepada panitia pemilihan.'
  );
  const [success, setSuccess] = useState(false);

  useEffect(() => {
    if (!candidateId || !token) {
      return;
    }

    const fetchCandidateData = async () => {
      try {
        const res = await api.get(`/candidates/public/${candidateId}`, { params: { token } });
        const data: CandidateDetail = res.data;
        setCandidate(data);
        setName(data.name || '');
        setVision(data.vision || '');
        setMission(data.mission || '');
        setPhotoBase64(data.photo || null);
      } catch (err: any) {
        console.error('Failed to fetch candidate slot:', err);
        setError(err.response?.data?.detail || 'Data kandidat tidak ditemukan atau link sudah tidak berlaku.');
      } finally {
        setLoading(false);
      }
    };

    fetchCandidateData();
  }, [candidateId, token]);

  const handleFileUpload = (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (file) {
      if (file.size > 5 * 1024 * 1024) {
        setError('Ukuran foto maksimal 5 MB.');
        return;
      }
      const reader = new FileReader();
      reader.onloadend = () => {
        setPhotoBase64(reader.result as string);
        setError(null);
      };
      reader.readAsDataURL(file);
    }
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!candidateId || !token) return;

    if (!name.trim()) {
      setError('Nama lengkap calon Geuchik wajib diisi.');
      return;
    }

    if (!photoBase64) {
      setError('Pas foto profil resmi wajib diunggah.');
      return;
    }

    setSubmitting(true);
    setError(null);

    try {
      const res = await api.put(
        `/candidates/public/${candidateId}`,
        {
          name: name.trim(),
          vision: vision.trim() || null,
          mission: mission.trim() || null,
          photo: photoBase64,
        },
        { params: { token } }
      );

      setCandidate(res.data);
      setSuccess(true);
    } catch (err: any) {
      console.error('Submission error:', err);
      setError(err.response?.data?.detail || 'Gagal menyimpan profil kandidat. Silakan coba lagi.');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div
      style={{
        minHeight: '100vh',
        backgroundColor: 'var(--bg-primary)',
        color: 'var(--text-primary)',
        padding: '2.5rem 1rem',
        display: 'flex',
        flexDirection: 'column',
        alignItems: 'center',
        position: 'relative',
        overflowX: 'hidden',
      }}
    >
      {/* Background glow decoration */}
      <div
        style={{
          position: 'absolute',
          top: '-10%',
          left: '50%',
          transform: 'translateX(-50%)',
          width: '500px',
          height: '500px',
          background: 'var(--accent-primary)',
          filter: 'blur(160px)',
          opacity: 0.12,
          borderRadius: '50%',
          pointerEvents: 'none',
        }}
      />

      <div style={{ width: '100%', maxWidth: '640px', position: 'relative', zIndex: 1 }}>
        {/* Brand Header */}
        <div style={{ textAlign: 'center', marginBottom: '2rem' }}>
          <div
            style={{
              width: 54,
              height: 54,
              borderRadius: '14px',
              background: 'linear-gradient(135deg, var(--accent-primary) 0%, var(--accent-hover) 100%)',
              display: 'inline-flex',
              alignItems: 'center',
              justifyContent: 'center',
              fontWeight: 800,
              color: '#ffffff',
              boxShadow: '0 6px 20px var(--accent-glow)',
              fontSize: '1.6rem',
              marginBottom: '1rem',
            }}
          >
            G
          </div>
          <h1 style={{ fontSize: '1.8rem', fontWeight: 700, marginBottom: '0.4rem' }}>
            Formulir Profil Calon Geuchik
          </h1>
          <p style={{ color: 'var(--text-secondary)', fontSize: '0.95rem' }}>
            Lengkapi data diri, pas foto resmi, serta visi dan misi pencalonan Anda
          </p>
        </div>

        {loading ? (
          <div className="glass-panel" style={{ padding: '3rem', textAlign: 'center', color: 'var(--text-secondary)' }}>
            Memuat data calon kandidat...
          </div>
        ) : error && !candidate ? (
          <div className="glass-panel animate-fade-in" style={{ padding: '2.5rem', textAlign: 'center' }}>
            <div
              style={{
                width: 60,
                height: 60,
                borderRadius: '50%',
                background: 'rgba(239, 68, 68, 0.15)',
                color: 'var(--danger)',
                display: 'inline-flex',
                alignItems: 'center',
                justifyContent: 'center',
                marginBottom: '1.2rem',
              }}
            >
              <AlertCircle size={32} />
            </div>
            <h2 style={{ fontSize: '1.4rem', fontWeight: 700, marginBottom: '0.5rem' }}>Link Tidak Valid</h2>
            <p style={{ color: 'var(--text-secondary)', marginBottom: '1.5rem', fontSize: '0.9rem' }}>{error}</p>
            <Link to="/login" className="btn btn-secondary">
              <ArrowLeft size={16} /> Ke Halaman Login
            </Link>
          </div>
        ) : success ? (
          <div className="glass-panel animate-fade-in" style={{ padding: '3rem 2rem', textAlign: 'center' }}>
            <div
              style={{
                width: 72,
                height: 72,
                borderRadius: '50%',
                background: 'rgba(16, 185, 129, 0.15)',
                color: 'var(--success)',
                display: 'inline-flex',
                alignItems: 'center',
                justifyContent: 'center',
                marginBottom: '1.5rem',
              }}
            >
              <CheckCircle size={42} />
            </div>
            <h2 style={{ fontSize: '1.6rem', fontWeight: 700, marginBottom: '0.5rem', color: 'var(--text-primary)' }}>
              Profil Berhasil Disimpan & Diperbarui!
            </h2>
            <p style={{ color: 'var(--text-secondary)', lineHeight: 1.6, marginBottom: '1.8rem', fontSize: '0.95rem' }}>
              Terima kasih, <strong>{name}</strong>. Data profil Anda untuk <strong>Nomor Urut {candidate?.candidate_number}</strong> pada pemilihan <em>"{candidate?.election_name}"</em> telah berhasil diperbarui dan tampil di sistem panitia pemilihan.
            </p>

            {photoBase64 && (
              <div style={{ marginBottom: '2rem' }}>
                <img
                  src={photoBase64}
                  alt={name}
                  style={{
                    width: '130px',
                    height: '130px',
                    objectFit: 'cover',
                    borderRadius: '16px',
                    border: '3px solid var(--accent-primary)',
                    boxShadow: '0 6px 20px var(--accent-glow)',
                  }}
                />
              </div>
            )}

            <button onClick={() => setSuccess(false)} className="btn btn-secondary">
              Perbarui Kembali Data Profil
            </button>
          </div>
        ) : (
          <div className="glass-panel animate-fade-in" style={{ padding: '2.5rem' }}>
            {/* Candidate Slot Info Card */}
            {candidate && (
              <div
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  gap: '1rem',
                  padding: '1rem',
                  borderRadius: '12px',
                  backgroundColor: 'var(--accent-bg-subtle)',
                  border: '1px solid var(--accent-glow-subtle)',
                  marginBottom: '1.5rem',
                }}
              >
                <div
                  style={{
                    width: '52px',
                    height: '52px',
                    borderRadius: '12px',
                    background: 'var(--accent-primary)',
                    color: '#ffffff',
                    display: 'flex',
                    flexDirection: 'column',
                    alignItems: 'center',
                    justifyContent: 'center',
                    fontWeight: 800,
                    fontSize: '1.2rem',
                    flexShrink: 0,
                  }}
                >
                  <span style={{ fontSize: '0.65rem', textTransform: 'uppercase', lineHeight: 1 }}>NO.</span>
                  {candidate.candidate_number}
                </div>
                <div>
                  <div style={{ fontSize: '0.82rem', color: 'var(--text-secondary)', textTransform: 'uppercase', letterSpacing: '0.5px' }}>
                    {candidate.election_name}
                  </div>
                  <div style={{ fontSize: '1.1rem', fontWeight: 700, color: 'var(--text-primary)' }}>
                    Kandidat Nomor Urut {candidate.candidate_number}
                  </div>
                </div>
              </div>
            )}

            {error && (
              <div
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  gap: '12px',
                  padding: '12px 16px',
                  borderRadius: '10px',
                  backgroundColor: 'rgba(239, 68, 68, 0.12)',
                  border: '1px solid var(--danger)',
                  color: 'var(--danger)',
                  fontSize: '0.9rem',
                  marginBottom: '1.5rem',
                }}
              >
                <AlertCircle size={20} style={{ flexShrink: 0 }} />
                <span>{error}</span>
              </div>
            )}

            <form onSubmit={handleSubmit} style={{ display: 'flex', flexDirection: 'column', gap: '1.3rem' }}>
              {/* Nama Lengkap */}
              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, color: 'var(--text-secondary)', marginBottom: '6px' }}>
                  Nama Lengkap & Gelar Calon Geuchik *
                </label>
                <div style={{ position: 'relative' }}>
                  <input
                    type="text"
                    className="input-field"
                    placeholder="Contoh: Teuku Iskandar, S.Sos"
                    value={name}
                    onChange={(e) => setName(e.target.value)}
                    required
                    style={{ paddingLeft: '2.5rem' }}
                  />
                  <User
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

              {/* Upload Foto Profil Langsung */}
              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, color: 'var(--text-secondary)', marginBottom: '6px' }}>
                  Pas Foto Resmi Calon Geuchik *
                </label>
                <div
                  style={{
                    border: '2px dashed var(--border-color)',
                    borderRadius: '12px',
                    padding: '1.5rem',
                    textAlign: 'center',
                    background: 'var(--bg-secondary)',
                    transition: 'all 0.2s ease',
                  }}
                >
                  {photoBase64 ? (
                    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: '1rem' }}>
                      <img
                        src={photoBase64}
                        alt="Preview Foto"
                        style={{
                          width: '130px',
                          height: '130px',
                          objectFit: 'cover',
                          borderRadius: '14px',
                          border: '2px solid var(--accent-primary)',
                          boxShadow: '0 4px 15px var(--accent-glow)',
                        }}
                      />
                      <label className="btn btn-secondary" style={{ padding: '6px 14px', fontSize: '0.82rem', cursor: 'pointer' }}>
                        <Upload size={14} /> Ganti Foto Lain
                        <input type="file" accept="image/*" onChange={handleFileUpload} style={{ display: 'none' }} />
                      </label>
                    </div>
                  ) : (
                    <div>
                      <div
                        style={{
                          width: 48,
                          height: 48,
                          borderRadius: '50%',
                          background: 'var(--accent-bg-subtle)',
                          color: 'var(--accent-primary)',
                          display: 'inline-flex',
                          alignItems: 'center',
                          justifyContent: 'center',
                          marginBottom: '0.8rem',
                        }}
                      >
                        <ImageIcon size={24} />
                      </div>
                      <div style={{ fontSize: '0.92rem', fontWeight: 600, marginBottom: '2px' }}>
                        Pilih foto resmi dari galeri / perangkat Anda
                      </div>
                      <div style={{ fontSize: '0.8rem', color: 'var(--text-muted)', marginBottom: '1rem' }}>
                        Format PNG, JPG, JPEG (Maks. 5 MB)
                      </div>
                      <label className="btn btn-primary" style={{ cursor: 'pointer', padding: '8px 18px', fontSize: '0.88rem' }}>
                        <Upload size={16} /> Upload Foto Profil
                        <input type="file" accept="image/*" onChange={handleFileUpload} style={{ display: 'none' }} />
                      </label>
                    </div>
                  )}
                </div>
              </div>

              {/* Visi */}
              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, color: 'var(--text-secondary)', marginBottom: '6px' }}>
                  Visi Kepemimpinan Gampong
                </label>
                <textarea
                  className="input-field"
                  rows={2}
                  placeholder="Contoh: Mewujudkan Gampong yang Mandiri, Sejahtera, dan Berbudaya Islami..."
                  value={vision}
                  onChange={(e) => setVision(e.target.value)}
                  style={{ resize: 'vertical' }}
                />
              </div>

              {/* Misi */}
              <div>
                <label style={{ display: 'block', fontSize: '0.85rem', fontWeight: 600, color: 'var(--text-secondary)', marginBottom: '6px' }}>
                  Misi & Program Kerja Gampong
                </label>
                <textarea
                  className="input-field"
                  rows={4}
                  placeholder="Tuliskan butir-butir program kerja Anda (contoh: 1. Transparansi anggaran desa, 2. Pelayanan cepat digital...)"
                  value={mission}
                  onChange={(e) => setMission(e.target.value)}
                  style={{ resize: 'vertical' }}
                />
              </div>

              <button
                type="submit"
                className="btn btn-primary"
                disabled={submitting}
                style={{
                  width: '100%',
                  padding: '14px',
                  fontSize: '1rem',
                  marginTop: '0.8rem',
                }}
              >
                {submitting ? 'Menyimpan Profil...' : 'Simpan & Publikasikan Profil Saya'}
              </button>
            </form>
          </div>
        )}

        <div style={{ textAlign: 'center', marginTop: '2rem' }}>
          <Link
            to="/login"
            style={{
              display: 'inline-flex',
              alignItems: 'center',
              gap: '6px',
              fontSize: '0.85rem',
              color: 'var(--text-secondary)',
            }}
          >
            <ArrowLeft size={16} /> Ke Halaman Login Panitia
          </Link>
        </div>
      </div>
    </div>
  );
};

export default PublicCandidateRegister;
