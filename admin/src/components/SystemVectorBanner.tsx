import React from 'react';
import { useNavigate } from 'react-router-dom';
import { Users, UserSquare, Vote, Activity, ShieldCheck, ArrowUpRight } from 'lucide-react';

interface SystemVectorBannerProps {
  electionName?: string | null;
  totalVoters: number;
  verifiedVoters: number;
  totalVoted: number;
  blockchainConfirmed: number;
  blockchainPending: number;
}

/**
 * Generated compact SVG vector illustration & quick command card for Dashboard right column:
 * Depicts the GeuchikVote flow (DPT -> Face AI -> Anonymous Ballot -> Blockchain Smart Contract)
 * cleanly synced with theme variables, plus 1-click navigation shortcuts for panitia UX.
 */
const SystemVectorBanner: React.FC<SystemVectorBannerProps> = ({
  electionName,
  totalVoters,
  verifiedVoters,
  totalVoted,
  blockchainConfirmed,
  blockchainPending,
}) => {
  const navigate = useNavigate();

  return (
    <section
      className="glass-panel"
      style={{
        padding: '1.25rem 1.3rem',
        display: 'flex',
        flexDirection: 'column',
        gap: '1rem',
        position: 'relative',
        overflow: 'hidden',
      }}
    >
      {/* Header */}
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: '8px' }}>
        <div>
          <span
            style={{
              display: 'inline-flex',
              alignItems: 'center',
              gap: '5px',
              fontSize: '0.68rem',
              fontWeight: 800,
              textTransform: 'uppercase',
              letterSpacing: '0.7px',
              padding: '3px 8px',
              borderRadius: '999px',
              background: 'var(--accent-bg-subtle)',
              color: 'var(--accent-primary)',
            }}
          >
            <ShieldCheck size={12} /> Arsitektur Sistem
          </span>
          <h2 style={{ fontSize: '1.08rem', margin: '6px 0 2px 0' }}>Alur E-Voting GeuchikVote</h2>
          <p style={{ fontSize: '0.78rem', color: 'var(--text-secondary)', margin: 0 }}>
            {electionName
              ? `Monitoring sesi "${electionName}" dari DPT hingga smart contract`
              : 'DPT -> Biometrik Wajah AI -> Surat Suara Anonim -> Blockchain'}
          </p>
        </div>
      </div>

      {/* Generated Vector Scene: 2x2 Connected Pipeline */}
      <div
        style={{
          borderRadius: '12px',
          background: 'var(--bg-secondary)',
          border: '1px solid var(--border-color)',
          padding: '0.75rem',
        }}
      >
        <svg
          viewBox="0 0 420 236"
          fill="none"
          xmlns="http://www.w3.org/2000/svg"
          style={{ width: '100%', height: 'auto', display: 'block' }}
          role="img"
          aria-label="Ilustrasi vektor sistem E-Voting Biometrik dan Blockchain GeuchikVote"
        >
          <defs>
            <linearGradient id="svPanelGrad" x1="0" y1="0" x2="1" y2="1">
              <stop offset="0%" stopColor="#EF4444" />
              <stop offset="100%" stopColor="#B91C1C" />
            </linearGradient>
            <pattern id="svGridPts" width="18" height="18" patternUnits="userSpaceOnUse">
              <circle cx="2" cy="2" r="0.9" fill="var(--text-muted)" fillOpacity="0.16" />
            </pattern>
          </defs>

          <rect x="0" y="0" width="420" height="236" rx="10" fill="url(#svGridPts)" />

          {/* Connecting Flow Arrows (1 -> 2 -> 3 -> 4) */}
          {/* 1 -> 2 */}
          <path d="M196 58 H222" stroke="#06B6D4" strokeWidth="2.2" strokeDasharray="4 4" className="gv-arch-dash" />
          <polygon points="220,54 227,58 220,62" fill="#06B6D4" />

          {/* 2 -> 3 (down-right to down-right/down-left route: 2 down to 4 OR 2 -> 3 diagonal cleanly) */}
          <path
            d="M318 106 V118 C318 122 315 124 311 124 H108 C104 124 102 126 102 130 V135"
            stroke="#EF4444"
            strokeWidth="2"
            strokeDasharray="4 4"
            className="gv-arch-dash"
            fill="none"
          />
          <polygon points="98,133 102,140 106,133" fill="#EF4444" />

          {/* 3 -> 4 */}
          <path d="M196 184 H222" stroke="#10B981" strokeWidth="2.2" strokeDasharray="4 4" className="gv-arch-dash" />
          <polygon points="220,180 227,184 220,188" fill="#10B981" />

          {/* NODE 1: DPT & NIK */}
          <g transform="translate(12, 12)">
            <rect x="0" y="0" width="184" height="94" rx="11" fill="var(--bg-card-solid)" stroke="var(--border-color)" strokeWidth="1.2" />
            {/* Mini Phone Vector */}
            <g transform="translate(12, 18)">
              <rect x="0" y="0" width="38" height="56" rx="7" fill="#0F172A" stroke="#334155" strokeWidth="1.2" />
              <rect x="3" y="5" width="32" height="45" rx="4" fill="#FFFFFF" />
              <rect x="3" y="5" width="32" height="10" rx="3" fill="url(#svPanelGrad)" />
              <circle cx="11" cy="24" r="4" fill="rgba(239,68,68,0.16)" />
              <circle cx="11" cy="23" r="1.6" fill="#DC2626" />
              <rect x="18" y="21" width="13" height="2.4" rx="1.2" fill="#CBD5E1" />
              <rect x="18" y="26" width="10" height="2" rx="1" fill="#E2E8F0" />
              <rect x="7" y="34" width="24" height="6" rx="3" fill="#10B981" />
            </g>
            <rect x="60" y="14" width="46" height="16" rx="8" fill="rgba(239,68,68,0.12)" />
            <text x="83" y="25" textAnchor="middle" fill="var(--accent-primary)" fontSize="8.5" fontWeight="800" fontFamily="Outfit, sans-serif">
              1. DPT
            </text>
            <text x="172" y="25" textAnchor="end" fill="var(--text-secondary)" fontSize="9.5" fontWeight="700" fontFamily="Outfit, sans-serif">
              {totalVoters} Warga
            </text>
            <text x="60" y="47" fill="var(--text-primary)" fontSize="11.5" fontWeight="800" fontFamily="Outfit, sans-serif">
              Aktivasi NIK
            </text>
            <text x="60" y="62" fill="var(--text-secondary)" fontSize="9.2" fontFamily="Outfit, sans-serif">
              Pemilih terdaftar di
            </text>
            <text x="60" y="74" fill="var(--text-secondary)" fontSize="9.2" fontFamily="Outfit, sans-serif">
              DPT aktifkan akun
            </text>
          </g>

          {/* NODE 2: BIOMETRIK WAJAH AI */}
          <g transform="translate(226, 12)">
            <rect x="0" y="0" width="182" height="94" rx="11" fill="var(--bg-card-solid)" stroke="var(--border-color)" strokeWidth="1.2" />
            {/* Face Scan Vector */}
            <g transform="translate(10, 19)">
              <path d="M5 10 V4 H11 M33 4 H39 V10 M5 42 V48 H11 M33 48 H39 V42" stroke="#06B6D4" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" />
              <circle cx="22" cy="21" r="8" fill="rgba(6,182,212,0.12)" stroke="#06B6D4" strokeWidth="1.5" />
              <path d="M10 41 C10 33 34 33 34 41" fill="rgba(6,182,212,0.1)" stroke="#06B6D4" strokeWidth="1.5" strokeLinecap="round" />
              <line x1="7" y1="12" x2="37" y2="12" stroke="#EF4444" strokeWidth="1.8" strokeLinecap="round" className="gv-arch-scan" />
            </g>
            <rect x="58" y="14" width="52" height="16" rx="8" fill="rgba(6,182,212,0.14)" />
            <text x="84" y="25" textAnchor="middle" fill="#06B6D4" fontSize="8.5" fontWeight="800" fontFamily="Outfit, sans-serif">
              2. FACE AI
            </text>
            <text x="170" y="25" textAnchor="end" fill="#10B981" fontSize="9.5" fontWeight="700" fontFamily="Outfit, sans-serif">
              {verifiedVoters} Siap
            </text>
            <text x="58" y="47" fill="var(--text-primary)" fontSize="11.5" fontWeight="800" fontFamily="Outfit, sans-serif">
              Biometrik Wajah
            </text>
            <text x="58" y="62" fill="var(--text-secondary)" fontSize="9.2" fontFamily="Outfit, sans-serif">
              Cocokkan wajah asli
            </text>
            <text x="58" y="74" fill="var(--text-secondary)" fontSize="9.2" fontFamily="Outfit, sans-serif">
              sebelum coblos
            </text>
          </g>

          {/* NODE 3: BILIK SUARA ANONIM */}
          <g transform="translate(12, 138)">
            <rect x="0" y="0" width="184" height="90" rx="11" fill="var(--bg-card-solid)" stroke="var(--border-color)" strokeWidth="1.2" />
            {/* Ballot Box Mini Vector */}
            <g transform="translate(10, 18)">
              <rect x="13" y="0" width="18" height="20" rx="2.5" fill="#FFFFFF" stroke="#E2E8F0" strokeWidth="1" />
              <rect x="13" y="0" width="18" height="5" rx="2" fill="#DC2626" />
              <path d="M18 11 L21 13.5 L26 8.5" stroke="#10B981" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" />
              <path d="M3 24 L8 17 H36 L41 24 Z" fill="#CBD5E1" />
              <rect x="14" y="19.5" width="16" height="2.4" rx="1" fill="#0F172A" />
              <path d="M3 24 H41 V45 C41 48 39 50 36 50 H8 C5 50 3 48 3 45 V24 Z" fill="url(#svPanelGrad)" />
              <text x="22" y="40" textAnchor="middle" fill="#FFFFFF" fontSize="6.5" fontWeight="800" fontFamily="monospace">
                HASH
              </text>
            </g>
            <rect x="60" y="13" width="52" height="16" rx="8" fill="rgba(245,158,11,0.15)" />
            <text x="86" y="24" textAnchor="middle" fill="#F59E0B" fontSize="8.5" fontWeight="800" fontFamily="Outfit, sans-serif">
              3. COBLOS
            </text>
            <text x="172" y="24" textAnchor="end" fill="#F59E0B" fontSize="9.5" fontWeight="700" fontFamily="Outfit, sans-serif">
              {totalVoted} Suara
            </text>
            <text x="60" y="45" fill="var(--text-primary)" fontSize="11.5" fontWeight="800" fontFamily="Outfit, sans-serif">
              Suara Anonim
            </text>
            <text x="60" y="60" fill="var(--text-secondary)" fontSize="9.2" fontFamily="Outfit, sans-serif">
              Identitas voter dipisah,
            </text>
            <text x="60" y="72" fill="var(--text-secondary)" fontSize="9.2" fontFamily="Outfit, sans-serif">
              vote di-hash SHA-256
            </text>
          </g>

          {/* NODE 4: SMART CONTRACT BLOCKCHAIN */}
          <g transform="translate(226, 138)">
            <rect x="0" y="0" width="182" height="90" rx="11" fill="var(--bg-card-solid)" stroke="var(--border-color)" strokeWidth="1.2" />
            {/* Isometric Chain Blocks Vector */}
            <g transform="translate(8, 22)">
              <polygon points="4,10 14,4 24,10 24,23 14,29 4,23" fill="rgba(239,68,68,0.16)" stroke="#EF4444" strokeWidth="1.2" />
              <line x1="24" y1="16" x2="30" y2="16" stroke="#10B981" strokeWidth="1.8" />
              <polygon points="30,10 40,4 50,10 50,23 40,29 30,23" fill="rgba(16,185,129,0.16)" stroke="#10B981" strokeWidth="1.2" />
              <polygon points="17,28 27,22 37,28 37,41 27,47 17,41" fill="url(#svPanelGrad)" />
              <path d="M23.5 34.5 L26 37 L30.5 32" stroke="#FFFFFF" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" />
            </g>
            <rect x="64" y="13" width="52" height="16" rx="8" fill="rgba(16,185,129,0.15)" />
            <text x="90" y="24" textAnchor="middle" fill="#10B981" fontSize="8.5" fontWeight="800" fontFamily="Outfit, sans-serif">
              4. CHAIN
            </text>
            <text x="170" y="24" textAnchor="end" fill="#10B981" fontSize="9.5" fontWeight="700" fontFamily="Outfit, sans-serif">
              {blockchainConfirmed} OK{blockchainPending > 0 ? ` · ${blockchainPending} Wait` : ''}
            </text>
            <text x="64" y="45" fill="var(--text-primary)" fontSize="11.5" fontWeight="800" fontFamily="Outfit, sans-serif">
              Ledger Audit
            </text>
            <text x="64" y="60" fill="var(--text-secondary)" fontSize="9.2" fontFamily="Outfit, sans-serif">
              Bukti suara permanen
            </text>
            <text x="64" y="72" fill="var(--text-secondary)" fontSize="9.2" fontFamily="Outfit, sans-serif">
              di Smart Contract EVM
            </text>
          </g>
        </svg>
      </div>

      {/* Aksi Cepat Panitia (UX Mudah 1 Klik) */}
      <div>
        <div
          style={{
            fontSize: '0.74rem',
            fontWeight: 700,
            textTransform: 'uppercase',
            letterSpacing: '0.7px',
            color: 'var(--text-secondary)',
            marginBottom: '0.6rem',
          }}
        >
          Aksi Cepat Panitia
        </div>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(2, minmax(0, 1fr))', gap: '0.6rem' }}>
          <button type="button" className="quick-action-tile" onClick={() => navigate('/voters')}>
            <Users size={16} style={{ color: 'var(--accent-primary)', flexShrink: 0 }} />
            <span style={{ fontSize: '0.82rem', fontWeight: 600, flex: 1 }}>Kelola DPT</span>
            <ArrowUpRight size={14} style={{ color: 'var(--text-muted)' }} />
          </button>
          <button type="button" className="quick-action-tile" onClick={() => navigate('/candidates')}>
            <UserSquare size={16} style={{ color: '#f59e0b', flexShrink: 0 }} />
            <span style={{ fontSize: '0.82rem', fontWeight: 600, flex: 1 }}>Kandidat</span>
            <ArrowUpRight size={14} style={{ color: 'var(--text-muted)' }} />
          </button>
          <button type="button" className="quick-action-tile" onClick={() => navigate('/elections')}>
            <Vote size={16} style={{ color: '#06b6d4', flexShrink: 0 }} />
            <span style={{ fontSize: '0.82rem', fontWeight: 600, flex: 1 }}>Jadwal Sesi</span>
            <ArrowUpRight size={14} style={{ color: 'var(--text-muted)' }} />
          </button>
          <button type="button" className="quick-action-tile" onClick={() => navigate('/audit')}>
            <Activity size={16} style={{ color: 'var(--success)', flexShrink: 0 }} />
            <span style={{ fontSize: '0.82rem', fontWeight: 600, flex: 1 }}>Audit Logs</span>
            <ArrowUpRight size={14} style={{ color: 'var(--text-muted)' }} />
          </button>
        </div>
      </div>

      <style>{`
        @keyframes gvArchDash {
          to { stroke-dashoffset: -16; }
        }
        @keyframes gvArchScan {
          0%, 100% { transform: translateY(0px); opacity: 0.7; }
          50% { transform: translateY(24px); opacity: 1; }
        }
        .gv-arch-dash {
          animation: gvArchDash 1.1s linear infinite;
        }
        .gv-arch-scan {
          animation: gvArchScan 2.1s ease-in-out infinite;
        }
      `}</style>
    </section>
  );
};

export default SystemVectorBanner;
