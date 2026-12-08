import React, { useId } from 'react';
import { createPortal } from 'react-dom';

interface BallotScanLoaderProps {
  size?: number;
  message?: string;
}

/**
 * Vector Animated Loader matching Mobile's `BallotScanLoader`:
 * Kertas suara (dengan pita merah + ceklis hijau) muncul, di-scan sinar laser,
 * lalu meluncur masuk ke celah kotak suara merah dengan pantulan (bounce).
 */
export const BallotScanLoader: React.FC<BallotScanLoaderProps> = ({
  size = 190,
  message = 'Memproses data',
}) => {
  const height = Math.round(size * 0.95);
  const uid = useId().replace(/:/g, '');
  const lidGradId = `gvLidGrad-${uid}`;
  const boxGradId = `gvBoxBodyGrad-${uid}`;
  const laserGradId = `gvLaserGrad-${uid}`;
  const shadowId = `gvPaperShadow-${uid}`;
  const clipId = `gvBallotSlotClip-${uid}`;

  return (
    <div
      style={{
        display: 'flex',
        flexDirection: 'column',
        alignItems: 'center',
        justifyContent: 'center',
        userSelect: 'none',
      }}
    >
      <svg
        width={size}
        height={height}
        viewBox="0 0 200 190"
        fill="none"
        xmlns="http://www.w3.org/2000/svg"
        role="img"
        aria-label={message}
        style={{ overflow: 'visible' }}
      >
        <defs>
          <linearGradient id={lidGradId} x1="100" y1="98" x2="100" y2="124" gradientUnits="userSpaceOnUse">
            <stop offset="0%" stopColor="#F1F5F9" />
            <stop offset="100%" stopColor="#CBD5E1" />
          </linearGradient>
          <linearGradient id={boxGradId} x1="35" y1="124" x2="165" y2="178" gradientUnits="userSpaceOnUse">
            <stop offset="0%" stopColor="#EF4444" />
            <stop offset="100%" stopColor="#B91C1C" />
          </linearGradient>
          <linearGradient id={laserGradId} x1="60" y1="0" x2="140" y2="0" gradientUnits="userSpaceOnUse">
            <stop offset="0%" stopColor="#06B6D4" stopOpacity="0" />
            <stop offset="25%" stopColor="#06B6D4" stopOpacity="0.75" />
            <stop offset="50%" stopColor="#DC2626" stopOpacity="0.95" />
            <stop offset="75%" stopColor="#06B6D4" stopOpacity="0.75" />
            <stop offset="100%" stopColor="#06B6D4" stopOpacity="0" />
          </linearGradient>
          <filter id={shadowId} x="-20%" y="-20%" width="140%" height="140%">
            <feDropShadow dx="0" dy="4" stdDeviation="4" floodColor="#000000" floodOpacity="0.16" />
          </filter>
          {/* Clip area tepat di celah lubang kotak (y=108) agar kertas tampak masuk ke dalam kotak */}
          <clipPath id={clipId}>
            <rect x="0" y="0" width="200" height="111" />
          </clipPath>
        </defs>

        {/* Bayangan Kotak Suara di Lantai */}
        <ellipse cx="100" cy="182" rx="64" ry="8" fill="rgba(0,0,0,0.14)" />

        {/* Kertas Suara + Laser Scan (diklip di garis slot kotak) */}
        <g clipPath={`url(#${clipId})`}>
          <g className="gv-ballot-paper">
            {/* Kertas Putih */}
            <rect
              x="68"
              y="18"
              width="64"
              height="84"
              rx="8"
              fill="#FFFFFF"
              stroke="#E2E8F0"
              strokeWidth="1.4"
              filter={`url(#${shadowId})`}
            />
            {/* Header Pita Merah */}
            <path d="M68 26 C68 21.58 71.58 18 76 18 H124 C128.42 18 132 21.58 132 26 V37 H68 V26 Z" fill="#DC2626" />
            <line x1="78" y1="27.5" x2="122" y2="27.5" stroke="rgba(255,255,255,0.88)" strokeWidth="2.2" strokeLinecap="round" />

            {/* Baris Konten & Centang Hijau */}
            <line x1="77" y1="50" x2="108" y2="50" stroke="#CBD5E1" strokeWidth="2.6" strokeLinecap="round" />
            <line x1="77" y1="59" x2="99" y2="59" stroke="#E2E8F0" strokeWidth="2.6" strokeLinecap="round" />

            <circle cx="117" cy="54" r="8.5" fill="rgba(16,185,129,0.16)" />
            <path
              d="M113 54.2 L116 57.2 L121.5 50.5"
              stroke="#10B981"
              strokeWidth="2.2"
              strokeLinecap="round"
              strokeLinejoin="round"
            />

            <line x1="77" y1="73" x2="105" y2="73" stroke="#E2E8F0" strokeWidth="2.6" strokeLinecap="round" />
            <line x1="77" y1="82" x2="95" y2="82" stroke="#E2E8F0" strokeWidth="2.4" strokeLinecap="round" />

            {/* Sinar Laser Scanning */}
            <g className="gv-laser-beam">
              <rect x="61" y="16" width="78" height="5" rx="2.5" fill={`url(#${laserGradId})`} />
              <line x1="65" y1="18.5" x2="135" y2="18.5" stroke="#FFFFFF" strokeWidth="1.4" strokeLinecap="round" />
            </g>
          </g>
        </g>

        {/* Kotak Suara Digital (Squash & Stretch Bounce saat kertas masuk) */}
        <g className="gv-ballot-box">
          {/* Tutup Atas Perspektif 3D */}
          <path
            d="M35 124 L47 98 H153 L165 124 Z"
            fill={`url(#${lidGradId})`}
            stroke="#94A3B8"
            strokeWidth="1.3"
          />

          {/* Celah Lubang Suara di Tutup Atas */}
          <rect x="71" y="108" width="58" height="7" rx="3.5" fill="#0F172A" stroke="#64748B" strokeWidth="1" />

          {/* Badan Depan Kotak */}
          <path
            d="M35 124 H165 V162 C165 170.84 157.84 178 149 178 H51 C42.16 178 35 170.84 35 162 V124 Z"
            fill={`url(#${boxGradId})`}
            stroke="#991B1B"
            strokeWidth="1.5"
          />

          {/* Highlight Kilau Kiri */}
          <rect x="39" y="128" width="9" height="40" rx="4" fill="rgba(255,255,255,0.18)" />

          {/* Emblem Resmi Emas & Putih + Ceklis */}
          <circle cx="100" cy="150" r="15.5" fill="#FDE68A" />
          <circle cx="100" cy="150" r="12.5" fill="#FFFFFF" />
          <path
            d="M94.5 150.2 L98.5 154 L106 146"
            stroke="#DC2626"
            strokeWidth="2.4"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </g>
      </svg>

      <div
        style={{
          marginTop: '12px',
          fontSize: '0.96rem',
          fontWeight: 700,
          color: 'var(--text-primary)',
          letterSpacing: '0.3px',
          display: 'flex',
          alignItems: 'center',
          gap: '2px',
        }}
      >
        <span>{message}</span>
        <span className="gv-loading-dots" aria-hidden="true">
          ...
        </span>
      </div>

      <style>{`
        @keyframes gvPaperCycle {
          0% {
            transform: translateY(-16px) rotate(-2deg);
            opacity: 0;
          }
          12% {
            transform: translateY(8px) rotate(1.5deg);
            opacity: 1;
          }
          25% {
            transform: translateY(10px) rotate(0deg);
            opacity: 1;
          }
          38% {
            transform: translateY(12px) rotate(0deg);
            opacity: 1;
          }
          50% {
            transform: translateY(10px) rotate(0deg);
            opacity: 1;
          }
          76% {
            transform: translateY(102px) rotate(0deg);
            opacity: 1;
          }
          80% {
            transform: translateY(108px) rotate(0deg);
            opacity: 0;
          }
          100% {
            transform: translateY(108px) rotate(0deg);
            opacity: 0;
          }
        }

        @keyframes gvLaserCycle {
          0%, 24% {
            transform: translateY(0px);
            opacity: 0;
          }
          27% {
            transform: translateY(2px);
            opacity: 1;
          }
          48% {
            transform: translateY(80px);
            opacity: 1;
          }
          52%, 100% {
            transform: translateY(82px);
            opacity: 0;
          }
        }

        @keyframes gvBoxBounce {
          0%, 74% {
            transform: scaleY(1);
          }
          82% {
            transform: scaleY(0.94);
          }
          90% {
            transform: scaleY(1.015);
          }
          100% {
            transform: scaleY(1);
          }
        }

        @keyframes gvDotsClip {
          0%, 24% { width: 0ch; }
          25%, 49% { width: 0.7ch; }
          50%, 74% { width: 1.4ch; }
          75%, 100% { width: 2.2ch; }
        }

        .gv-ballot-paper {
          transform-box: fill-box;
          transform-origin: center center;
          animation: gvPaperCycle 2.2s cubic-bezier(0.45, 0, 0.25, 1) infinite;
        }

        .gv-laser-beam {
          animation: gvLaserCycle 2.2s linear infinite;
        }

        .gv-ballot-box {
          transform-box: fill-box;
          transform-origin: center bottom;
          animation: gvBoxBounce 2.2s ease-in-out infinite;
        }

        .gv-loading-dots {
          display: inline-block;
          overflow: hidden;
          vertical-align: bottom;
          animation: gvDotsClip 1.4s steps(4, end) infinite;
        }
      `}</style>
    </div>
  );
};

interface BallotLoadingOverlayProps {
  visible: boolean;
  message?: string;
}

/**
 * Overlay Glassmorphism Penuh dengan Backdrop Blur (konsisten dengan `BallotLoadingOverlay` di Mobile).
 */
export const BallotLoadingOverlay: React.FC<BallotLoadingOverlayProps> = ({
  visible,
  message = 'Memproses data...',
}) => {
  if (!visible || typeof document === 'undefined') return null;

  return createPortal(
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 100000,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        backgroundColor: 'color-mix(in srgb, var(--bg-primary) 72%, transparent)',
        backdropFilter: 'blur(14px)',
        WebkitBackdropFilter: 'blur(14px)',
        animation: 'fadeIn 0.18s ease forwards',
      }}
      role="status"
      aria-live="polite"
    >
      <BallotScanLoader size={205} message={message} />
    </div>,
    document.body
  );
};

export default BallotScanLoader;
