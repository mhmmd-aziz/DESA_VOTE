import axios from 'axios';

// Gunakan VITE_API_URL saat build/deploy; fallback otomatis ke hostname yang sama di port 8000
// agar halaman publik kandidat & admin tetap berjalan saat diakses lewat IP LAN.
const dynamicHost =
  typeof window !== 'undefined' && window.location.hostname
    ? window.location.hostname
    : '127.0.0.1';
const dynamicProtocol =
  typeof window !== 'undefined' && window.location.protocol === 'https:'
    ? 'https:'
    : 'http:';

const API_BASE_URL =
  import.meta.env.VITE_API_URL || `${dynamicProtocol}//${dynamicHost}:8000/api`;

const api = axios.create({
  baseURL: API_BASE_URL,
});

// Request interceptor to attach Bearer token
api.interceptors.request.use(
  (config) => {
    const token = localStorage.getItem('token');
    if (token) {
      config.headers.Authorization = `Bearer ${token}`;
    }
    return config;
  },
  (error) => Promise.reject(error)
);

// Response interceptor to handle 401/invalid role 403
api.interceptors.response.use(
  (response) => response,
  (error) => {
    const status = error.response?.status;
    const role = localStorage.getItem('role');
    if (status === 401 || (status === 403 && role !== 'admin' && role !== 'panitia')) {
      localStorage.removeItem('token');
      localStorage.removeItem('username');
      localStorage.removeItem('role');
      if (window.location.pathname !== '/login') {
        window.location.href = '/login';
      }
    }
    return Promise.reject(error);
  }
);

export default api;
