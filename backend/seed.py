from datetime import datetime, timedelta, timezone
from app.core.database import SessionLocal
from app.models.role import Role
from app.models.user import User, UserStatus
from app.models.election import Election, ElectionStatus
from app.models.candidate import Candidate, CandidateStatus
from app.models.voter import Voter, VoterStatus
from app.models.audit import AuditLog
from app.utils.security import get_password_hash

def seed():
    db = SessionLocal()
    try:
        print("[INFO] Seeding database...")

        # 1. Seed Roles
        role_names = ["admin", "panitia", "voter"]
        roles = {}
        for r_name in role_names:
            role = db.query(Role).filter(Role.name == r_name).first()
            if not role:
                role = Role(name=r_name)
                db.add(role)
                db.flush()
                print(f"Created role: {r_name}")
            roles[r_name] = role

        # 2. Seed Admin User
        admin_user = db.query(User).filter(User.username == "admin").first()
        if not admin_user:
            admin_user = User(
                role_id=roles["admin"].id,
                username="admin",
                email="admin@desa.id",
                password_hash=get_password_hash("admin123"),
                status=UserStatus.active
            )
            db.add(admin_user)
            db.flush()
            print("Created default admin user: admin / admin123")
        else:
            print("Admin user already exists.")

        # 3. Seed Sample Election
        election = db.query(Election).first()
        if not election:
            election = Election(
                name="Pemilihan Geuchik Gampong Periode 2026-2031",
                description="Pemilihan langsung Geuchik/Kepala Desa berbasis digital dan audit blockchain terdesentralisasi.",
                start_at=datetime.now(timezone.utc).replace(tzinfo=None) - timedelta(days=2),
                end_at=datetime.now(timezone.utc).replace(tzinfo=None) + timedelta(days=5),
                status=ElectionStatus.active
            )
            db.add(election)
            db.flush()
            print("Created active election session.")

        # 4. Seed Sample Candidates
        c1 = db.query(Candidate).filter(Candidate.election_id == election.id, Candidate.candidate_number == 1).first()
        if not c1:
            c1 = Candidate(
                election_id=election.id,
                candidate_number=1,
                name="Teuku Iskandar, S.Sos",
                vision="Mewujudkan Gampong yang Mandiri, Sejahtera, dan Berbudaya Islami.",
                mission="1. Peningkatan transparansi anggaran dana desa.\n2. Digitalisasi layanan administrasi gampong.\n3. Pemberdayaan UMKM dan kepemudaan.",
                status=CandidateStatus.active
            )
            db.add(c1)

        c2 = db.query(Candidate).filter(Candidate.election_id == election.id, Candidate.candidate_number == 2).first()
        if not c2:
            c2 = Candidate(
                election_id=election.id,
                candidate_number=2,
                name="Cut Nyak Farida, M.Pd",
                vision="Pelayanan Publik Gampong Bersih, Humanis, Berkeadilan, dan Cepat.",
                mission="1. Penguatan program kesehatan posyandu & lansia.\n2. Revitalisasi sarana olahraga dan balai pengajian.\n3. Akselerasi konektivitas internet gampong.",
                status=CandidateStatus.active
            )
            db.add(c2)

        # 5. Seed Sample Voters
        # Tidak ada embedding palsu: semua pemilih demo harus mendaftarkan
        # wajah asli sendiri sebelum dapat mencoblos.
        sample_voters_data = [
            ("1101011504950001", "Muhammad Zulfikar", "voter1", VoterStatus.active),
            ("1101012008980002", "Siti Rahmah", "voter2", VoterStatus.active),
            ("1101010502010003", "Rizal Fahmi", "voter3", VoterStatus.pending),
            ("1101011211900004", "Nurul Hidayah", "voter4", VoterStatus.active),
        ]

        for nik, full_name, uname, status in sample_voters_data:
            existing_voter = db.query(Voter).filter(Voter.nik == nik).first()
            if not existing_voter:
                v_user = db.query(User).filter(User.username == uname).first()
                if not v_user:
                    v_user = User(
                        role_id=roles["voter"].id,
                        username=uname,
                        email=f"{uname}@warga.desa.id",
                        password_hash=get_password_hash("warga123"),
                        status=UserStatus.active
                    )
                    db.add(v_user)
                    db.flush()

                voter = Voter(
                    user_id=v_user.id,
                    nik=nik,
                    full_name=full_name,
                    face_embedding=None,
                    face_verified=False,
                    has_voted=False,
                    status=status
                )
                db.add(voter)

        # 6. Seed Sample Audit Log
        audit_exists = db.query(AuditLog).first()
        if not audit_exists:
            db.add(AuditLog(
                user_id=admin_user.id,
                action="INITIAL_SYSTEM_SETUP",
                entity_type="SYSTEM",
                entity_id=1,
                metadata_info={"details": "Inisialisasi sistem pemilu Geuchik dan pendaftaran akun administrator."}
            ))

        db.commit()
        print("[SUCCESS] Database seeding completed successfully!")
    except Exception as e:
        db.rollback()
        print(f"[ERROR] Error during seeding: {e}")
    finally:
        db.close()

if __name__ == "__main__":
    seed()
