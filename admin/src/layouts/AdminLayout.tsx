import { useState, useEffect, useRef } from 'react';
import { Outlet, NavLink, useNavigate, useLocation } from 'react-router-dom';
import { LayoutDashboard, Users, UserSquare, Vote, Activity, Sun, Moon, LogOut, Menu, X } from 'lucide-react';
import { BallotLoadingOverlay } from '../components/BallotLoader';

const ROUTE_LABELS: Record<string, string> = {
  '/dashboard': 'Menyiapkan Dashboard Pemilihan',
  '/voters': 'Memuat Data Pemilih (DPT)',
  '/candidates': 'Memuat Data Kandidat',
  '/elections': 'Memuat Jadwal Pemilihan',
  '/audit': 'Memuat Audit Logs',
};

const AdminLayout = () => {
  const navigate = useNavigate();
  const location = useLocation();
  const isFirstMount = useRef(true);
  const [navLoading, setNavLoading] = useState(false);
  const [navMessage, setNavMessage] = useState('Menyiapkan halaman');
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);
  const [theme, setTheme] = useState<'light' | 'dark'>(() => {
    return (localStorage.getItem('admin_theme') as 'light' | 'dark') || 'dark';
  });

  useEffect(() => {
    document.documentElement.setAttribute('data-theme', theme);
    localStorage.setItem('admin_theme', theme);
  }, [theme]);

  useEffect(() => {
    setMobileMenuOpen(false);
    if (isFirstMount.current) {
      isFirstMount.current = false;
      return;
    }
    setNavMessage(ROUTE_LABELS[location.pathname] || 'Menyiapkan halaman');
    setNavLoading(true);
    const timer = window.setTimeout(() => setNavLoading(false), 500);
    return () => window.clearTimeout(timer);
  }, [location.pathname]);

  const toggleTheme = () => {
    setTheme(prev => (prev === 'dark' ? 'light' : 'dark'));
  };

  const handleLogout = () => {
    localStorage.removeItem('token');
    localStorage.removeItem('username');
    localStorage.removeItem('role');
    navigate('/login');
  };

  return (
    <div className="admin-layout">
      {/* Mobile / Narrow Screen Top Header */}
      <header className="mobile-topbar">
        <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
          <div
            style={{
              width: 32,
              height: 32,
              borderRadius: '8px',
              background: 'linear-gradient(135deg, var(--accent-primary) 0%, var(--accent-hover) 100%)',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              fontWeight: 800,
              color: '#ffffff',
              fontSize: '0.95rem',
            }}
          >
            G
          </div>
          <span style={{ fontWeight: 700, fontSize: '1.05rem' }}>
            Geuchik<span style={{ color: 'var(--accent-primary)' }}>Vote</span>
          </span>
        </div>
        <button
          type="button"
          className="btn btn-secondary"
          style={{ padding: '7px 10px' }}
          onClick={() => setMobileMenuOpen((prev) => !prev)}
          aria-label={mobileMenuOpen ? 'Tutup Menu' : 'Buka Menu'}
        >
          {mobileMenuOpen ? <X size={18} /> : <Menu size={18} />}
        </button>
      </header>

      <div
        className={`sidebar-backdrop ${mobileMenuOpen ? 'open' : ''}`}
        onClick={() => setMobileMenuOpen(false)}
      />

      <aside className={`sidebar ${mobileMenuOpen ? 'open' : ''}`}>
        {/* Brand / Logo */}
        <div style={{ padding: '0.8rem 0 2rem 0', display: 'flex', alignItems: 'center', gap: '12px' }}>
          <div
            style={{
              width: 36,
              height: 36,
              borderRadius: '10px',
              background: 'linear-gradient(135deg, var(--accent-primary) 0%, var(--accent-hover) 100%)',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              fontWeight: 800,
              color: '#ffffff',
              boxShadow: '0 4px 12px var(--accent-glow)',
              fontSize: '1.1rem',
            }}
          >
            G
          </div>
          <div>
            <h2 style={{ fontSize: '1.2rem', margin: 0, fontWeight: 700, letterSpacing: '-0.3px' }}>
              Geuchik<span style={{ color: 'var(--accent-primary)', marginLeft: '2px' }}>Vote</span>
            </h2>
            <div style={{ fontSize: '0.72rem', color: 'var(--text-muted)', textTransform: 'uppercase', letterSpacing: '1px', fontWeight: 600 }}>
              Admin Panel
            </div>
          </div>
        </div>

        {/* Navigation */}
        <nav style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}>
          <NavLink to="/dashboard" className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}>
            <LayoutDashboard size={20} /> Dashboard
          </NavLink>
          <NavLink to="/voters" className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}>
            <Users size={20} /> Data Pemilih
          </NavLink>
          <NavLink to="/candidates" className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}>
            <UserSquare size={20} /> Kandidat
          </NavLink>
          <NavLink to="/elections" className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}>
            <Vote size={20} /> Pemilihan
          </NavLink>
          <NavLink to="/audit" className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}>
            <Activity size={20} /> Audit Logs
          </NavLink>
        </nav>

        {/* Footer Sidebar with Theme Toggle and Logout */}
        <div style={{ marginTop: 'auto', paddingTop: '1.5rem', borderTop: '1px solid var(--border-color)', display: 'flex', flexDirection: 'column', gap: '8px' }}>
          <button
            onClick={toggleTheme}
            className="theme-toggle-btn"
            title={`Ganti ke ${theme === 'dark' ? 'Tema Terang (Putih & Merah)' : 'Tema Gelap (Hitam Pekat & Merah)'}`}
          >
            {theme === 'dark' ? (
              <>
                <Sun size={18} style={{ color: 'var(--warning)' }} />
                <span>Mode Terang (Putih)</span>
              </>
            ) : (
              <>
                <Moon size={18} style={{ color: 'var(--accent-primary)' }} />
                <span>Mode Gelap (Hitam)</span>
              </>
            )}
          </button>

          <button onClick={handleLogout} className="btn btn-secondary" style={{ width: '100%' }}>
            <LogOut size={16} /> Logout
          </button>
        </div>
      </aside>

      <main className="main-content">
        <Outlet />
      </main>
      <BallotLoadingOverlay visible={navLoading} message={navMessage} />
    </div>
  );
};

export default AdminLayout;
