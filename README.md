# DESAVOTE — Geuchik Election System

Sistem pemilihan kepala desa (Geuchik) berbasis digital dengan arsitektur **Single Backend**, verifikasi biometrik wajah (**OpenCV YuNet + SFace + 3D Active Liveness**), pemisahan identitas pemilih dan surat suara (*Privacy by Design*), serta lapisan audit integritas berbasis **Blockchain (Solidity / Hardhat)**.

---

## Arsitektur & Komponen

| Komponen | Teknologi | Port Default |
| :--- | :--- | :--- |
| **Backend API & AI** | Python 3.10+, FastAPI, SQLAlchemy, Alembic, OpenCV (YuNet + SFace), Web3.py | `http://127.0.0.1:8000` (`/docs` untuk Swagger) |
| **Database** | MySQL 8.x (Laragon / lokal) — schema `geuchik_election` | `3306` / `3307` (sesuai `.env`) |
| **Blockchain** | Hardhat Local Node + Smart Contract `ElectionAudit.sol` (Solidity `0.8.20`) | `http://127.0.0.1:8545` |
| **Admin & Public Web** | React 19, TypeScript, Vite, Axios | `http://localhost:5173` |
| **Voter App** | Flutter (Android / iOS / Chrome Web) | `http://localhost:3000` (Web) |

---

## Prasyarat

- **Python** `3.10+`
- **Node.js** `18+` & **npm**
- **MySQL** (misal **Laragon** atau XAMPP)
- **Flutter SDK** (opsional, hanya jika menjalankan aplikasi pemilih)

---

## Cara Menjalankan Proyek (Dari Awal)

### 1. Siapkan Database & Konfigurasi `.env`
1. Jalankan MySQL (misal melalui Laragon) dan buat database kosong bernama `geuchik_election`:
   ```sql
   CREATE DATABASE IF NOT EXISTS geuchik_election;
   ```
2. Salin `backend/.env.example` menjadi `backend/.env`:
   ```powershell
   Copy-Item backend\.env.example backend\.env
   ```
3. Sesuaikan `DATABASE_URL` di `backend/.env` dengan port & kredensial MySQL Anda (contoh Laragon port `3307`):
   ```env
   DATABASE_URL=mysql+pymysql://root:@127.0.0.1:3307/geuchik_election
   ```

### 2. Install Dependencies
- **Blockchain:**
  ```powershell
  npm --prefix blockchain install
  ```
- **Admin Web:**
  ```powershell
  npm --prefix admin install
  ```
- **Backend Python:**
  ```powershell
  python -m venv backend\.venv
  backend\.venv\Scripts\pip.exe install -r backend\requirements.txt
  # Catatan: jika passlib 1.7.4 error dengan bcrypt 5.x, pin bcrypt==4.0.1:
  backend\.venv\Scripts\pip.exe install "bcrypt==4.0.1"
  ```

### 3. Migrasi Database & Seed Data Awal
```powershell
cd backend
.\.venv\Scripts\python.exe -m alembic upgrade head
.\.venv\Scripts\python.exe seed.py
cd ..
```

### 4. Jalankan Semua Service
Buka 3 terminal terpisah (atau gunakan `start_all.ps1` jika path Python sudah sesuai):

1. **Terminal 1 — Hardhat Local Node:**
   ```powershell
   cd blockchain
   npx hardhat node
   ```
   Lalu di terminal lain, deploy kontrak `ElectionAudit` (otomatis mengisi `BLOCKCHAIN_CONTRACT_ADDRESS` & `BLOCKCHAIN_PRIVATE_KEY` ke `backend/.env`):
   ```powershell
   npm --prefix blockchain run deploy:local
   ```

2. **Terminal 2 — FastAPI Backend:**
   ```powershell
   cd backend
   .\.venv\Scripts\python.exe -m uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
   ```

3. **Terminal 3 — React Admin Web:**
   ```powershell
   cd admin
   npm run dev -- --host
   ```

4. **Opsional — Aplikasi Pemilih (Flutter):**
   ```powershell
   cd mobile
   flutter pub get
   flutter run -d chrome --web-port 3000
   ```

---

## Akun Default (Hasil `seed.py`)

| Role | Kredensial | Akses |
| :--- | :--- | :--- |
| **Admin** | Username: `admin` / Password: `admin123` | Admin Web (`http://localhost:5173/login`) |
| **Pemilih (Voter 1)** | NIK: `1101011504950001` / Password: `warga123` | Aplikasi Pemilih (`http://localhost:3000`) |

> Detail akun dan alur pendaftaran wajah lengkap tersedia di [AKUN.MD](AKUN.MD).
