import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom';
import AdminLayout from './layouts/AdminLayout';
import Dashboard from './pages/Dashboard';
import Voters from './pages/Voters';
import Candidates from './pages/Candidates';
import Elections from './pages/Elections';
import Audit from './pages/Audit';
import Login from './pages/Login';
import PublicCandidateRegister from './pages/PublicCandidateRegister';

function hasValidAdminSession(): boolean {
  const token = localStorage.getItem('token');
  const role = localStorage.getItem('role');
  if (!token || (role !== 'admin' && role !== 'panitia')) {
    return false;
  }
  try {
    const parts = token.split('.');
    if (parts.length !== 3) return false;
    const base64 = parts[1].replace(/-/g, '+').replace(/_/g, '/');
    const payload = JSON.parse(atob(base64));
    if (typeof payload.exp === 'number' && payload.exp * 1000 <= Date.now()) {
      localStorage.removeItem('token');
      localStorage.removeItem('username');
      localStorage.removeItem('role');
      return false;
    }
    return true;
  } catch {
    return false;
  }
}

// Protected Route Component
const ProtectedRoute = ({ children }: { children: React.ReactNode }) => {
  if (!hasValidAdminSession()) {
    localStorage.removeItem('token');
    localStorage.removeItem('username');
    localStorage.removeItem('role');
    return <Navigate to="/login" replace />;
  }
  return <>{children}</>;
};

// Public Route (prevents logged in users from seeing login page)
const PublicRoute = ({ children }: { children: React.ReactNode }) => {
  if (hasValidAdminSession()) {
    return <Navigate to="/dashboard" replace />;
  }
  return <>{children}</>;
};

function App() {
  return (
    <BrowserRouter>
      <Routes>
        <Route
          path="/login"
          element={
            <PublicRoute>
              <Login />
            </PublicRoute>
          }
        />

        {/* Public unique link for candidate to self-complete their profile */}
        <Route path="/lengkapi-kandidat/:id" element={<PublicCandidateRegister />} />
        <Route path="/lengkapi-kandidat" element={<PublicCandidateRegister />} />
        <Route path="/pendaftaran-kandidat" element={<PublicCandidateRegister />} />

        <Route path="/" element={<Navigate to="/dashboard" replace />} />

        {/* Protected Admin Routes */}
        <Route
          element={
            <ProtectedRoute>
              <AdminLayout />
            </ProtectedRoute>
          }
        >
          <Route path="/dashboard" element={<Dashboard />} />
          <Route path="/voters" element={<Voters />} />
          <Route path="/candidates" element={<Candidates />} />
          <Route path="/elections" element={<Elections />} />
          <Route path="/audit" element={<Audit />} />
        </Route>

        {/* Fallback */}
        <Route path="*" element={<Navigate to="/dashboard" replace />} />
      </Routes>
    </BrowserRouter>
  );
}

export default App;
