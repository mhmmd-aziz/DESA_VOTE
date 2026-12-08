import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme.dart';
import '../../core/liveness_capture.dart';
import '../../core/api_service.dart';
import '../../core/ballot_loader.dart';
import '../../core/server_config_sheet.dart';
import '../auth/login_screen.dart';
import '../face/face_enrollment_screen.dart';
import '../results/quick_count_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const List<String> _bulanSingkat = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];

  String _voterName = 'Warga Gampong';
  String _nik = '';
  bool _faceVerified = false;
  bool _hasVoted = false;
  List<Map<String, dynamic>> _activeElections = [];
  Map<int, bool> _votedByElection = {};
  int? _activeElectionId;
  String? _activeElectionName;
  String? _activeElectionDescription;
  String? _activeElectionStartAt;
  String? _activeElectionEndAt;
  String? _loadError;
  bool _electionError = false;
  bool _isLoading = true;
  int _currentTabIndex = 0;
  Map<String, dynamic>? _quickCountData;

  @override
  void initState() {
    super.initState();
    _loadVoterData();
  }

  String? _formatDateShort(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return null;
    final day = dt.day.toString().padLeft(2, '0');
    final mon = _bulanSingkat[dt.month - 1];
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$day $mon ${dt.year}, $hh:$mm';
  }

  String? _formatScheduleText(String? startIso, String? endIso) {
    final s = _formatDateShort(startIso);
    final e = _formatDateShort(endIso);
    if (s != null && e != null) return '$s – $e';
    if (e != null) return 'Berakhir: $e';
    return null;
  }

  void _applySelectedElection(Map<String, dynamic>? election) {
    if (election == null) {
      _activeElectionId = null;
      _activeElectionName = null;
      _activeElectionDescription = null;
      _activeElectionStartAt = null;
      _activeElectionEndAt = null;
      _hasVoted = false;
      return;
    }
    final id = (election['id'] as num?)?.toInt();
    _activeElectionId = id;
    _activeElectionName = election['name']?.toString();
    _activeElectionDescription = election['description']?.toString();
    _activeElectionStartAt = election['start_at']?.toString();
    _activeElectionEndAt = election['end_at']?.toString();
    _hasVoted = id != null ? (_votedByElection[id] == true) : false;
  }

  void _selectElection(Map<String, dynamic> election) {
    setState(() {
      _applySelectedElection(election);
    });
    _loadQuickCountPreview(_activeElectionId);
  }

  Future<void> _loadQuickCountPreview(int? electionId) async {
    final res = await ApiService.getPublicResults(electionId: electionId);
    if (!mounted) return;
    if (res['success'] == true && res['data'] is Map) {
      setState(() {
        _quickCountData = Map<String, dynamic>.from(res['data'] as Map);
      });
    }
  }

  Future<void> _handleAuthExpired([String? reason]) async {
    await ApiService.clearAuth();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(reason ?? 'Sesi berakhir atau akun tidak aktif. Silakan masuk kembali.'),
        backgroundColor: const Color(0xFFDC2626),
      ),
    );
    AppLoading.navigateTo(
      context,
      const LoginScreen(),
      message: 'Mengalihkan ke halaman masuk...',
      replace: true,
    );
  }

  Future<void> _loadVoterData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
      _electionError = false;
    });

    // Ambil data lokal dulu
    final localData = await ApiService.getUserData();
    if (mounted) {
      setState(() {
        _voterName = localData['full_name']!.isNotEmpty ? localData['full_name']! : 'Warga Gampong';
        _nik = localData['nik'] ?? '';
      });
    }

    // Ambil data terbaru dari backend
    final res = await ApiService.getMyProfile();
    if (res['statusCode'] == 401 || res['statusCode'] == 403) {
      await _handleAuthExpired(res['message']?.toString());
      return;
    }

    String name = _voterName;
    String nik = _nik;
    bool faceVerified = _faceVerified;
    if (res['success'] == true && res['data'] is Map) {
      final data = res['data'] as Map;
      name = data['full_name'] ?? name;
      nik = data['nik'] ?? nik;
      faceVerified = data['face_verified'] == true;
    }

    // Ambil semua pemilihan aktif, cek status coblos tiap sesi, lalu pilih sesi aktif.
    final electionRes = await ApiService.getActiveElections();
    final bool electionError = electionRes['success'] != true;
    final List<Map<String, dynamic>> activeElections = (electionRes['success'] == true && electionRes['data'] is List)
        ? (electionRes['data'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : [];

    final Map<int, bool> votedByElection = {};
    for (final election in activeElections) {
      final int? eId = (election['id'] as num?)?.toInt();
      if (eId == null) continue;
      final statusRes = await ApiService.getMyVoteStatus(eId);
      if (statusRes['statusCode'] == 401 || statusRes['statusCode'] == 403) {
        await _handleAuthExpired(statusRes['message']?.toString());
        return;
      }
      if (statusRes['success'] == true && statusRes['data'] is Map) {
        votedByElection[eId] = statusRes['data']['has_voted'] == true;
      }
    }

    Map<String, dynamic>? selectedElection;
    if (activeElections.isNotEmpty) {
      if (_activeElectionId != null) {
        for (final el in activeElections) {
          if ((el['id'] as num?)?.toInt() == _activeElectionId) {
            selectedElection = el;
            break;
          }
        }
      }
      selectedElection ??= activeElections.firstWhere(
        (el) => votedByElection[(el['id'] as num?)?.toInt()] != true,
        orElse: () => activeElections.first,
      );
    }

    String? loadError;
    if (res['success'] != true) {
      loadError = res['message']?.toString() ?? 'Gagal memuat profil pemilih dari server.';
    } else if (electionError) {
      loadError = electionRes['message']?.toString() ?? 'Gagal memuat jadwal pemilihan dari server.';
    }

    if (mounted) {
      setState(() {
        _voterName = name;
        _nik = nik;
        _faceVerified = faceVerified;
        _activeElections = activeElections;
        _votedByElection = votedByElection;
        _applySelectedElection(selectedElection);
        _loadError = loadError;
        _electionError = electionError;
        _isLoading = false;
      });
    }
    await _loadQuickCountPreview(_activeElectionId);
  }

  Uint8List? _decodePhoto(dynamic rawPhoto) {
    if (rawPhoto == null) return null;
    final str = rawPhoto.toString().trim();
    if (str.isEmpty) return null;
    try {
      String base64Part = str;
      if (str.startsWith('data:')) {
        final commaIdx = str.indexOf(',');
        if (commaIdx == -1) return null;
        base64Part = str.substring(commaIdx + 1);
      }
      return base64Decode(base64Part);
    } catch (_) {
      return null;
    }
  }

  Future<void> _openFaceModule() async {
    if (_faceVerified) {
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Row(
            children: [
              Icon(Icons.verified_user_rounded, color: Color(0xFF10B981), size: 28),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Biometrik Wajah Aktif',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: Text(
            'Wajah Anda untuk NIK ${_nik.isEmpty ? "-" : _nik} sudah terdaftar di sistem dan akan diverifikasi ulang melalui kamera saat memasuki bilik suara.\n\nUntuk pembaruan data wajah, silakan hubungi panitia PPS.',
            style: const TextStyle(fontSize: 13.5, height: 1.4, color: Color(0xFF334155)),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Mengerti', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      _resetTab();
      return;
    }

    await AppLoading.navigateTo(
      context,
      FaceEnrollmentScreen(
        voterName: _voterName,
        nik: _nik,
      ),
      message: 'Membuka Modul Wajah...',
    );
    _resetTab();
    await _loadVoterData();
  }

  void _logout() async {
    await ApiService.clearAuth();
    if (!mounted) return;
    AppLoading.navigateTo(
      context,
      const LoginScreen(),
      message: 'Keluar dari akun...',
      replace: true,
    );
  }

  void _openBilikSuara() {
    // 0. HARUS ADA PEMILIHAN YANG SEDANG AKTIF
    if (_activeElectionId == null) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Row(
            children: [
              Icon(
                _electionError ? Icons.wifi_off_rounded : Icons.event_busy_rounded,
                color: const Color(0xFFF59E0B),
                size: 28,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _electionError ? 'Gagal Memuat Sesi Pemilihan' : 'Belum Ada Pemilihan Aktif',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: Text(
            _electionError
                ? (_loadError ?? 'Tidak dapat menghubungi server pemilihan. Periksa koneksi jaringan Anda lalu coba lagi.')
                : 'Saat ini tidak ada sesi pemilihan yang sedang berlangsung. '
                    'Silakan tunggu jadwal resmi dari panitia pemilihan Gampong.',
            style: const TextStyle(fontSize: 13.5, height: 1.4, color: Color(0xFF334155)),
          ),
          actions: [
            if (_electionError)
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _loadVoterData();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Coba Lagi', style: TextStyle(fontWeight: FontWeight.bold)),
              )
            else
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF59E0B),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Mengerti', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
          ],
        ),
      );
      _resetTab();
      return;
    }

    // 1. CEK APAKAH SUDAH MENGGUNAKAN HAK SUARA
    if (_hasVoted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 28),
              SizedBox(width: 10),
              Expanded(
                child: Text('Hak Suara Telah Digunakan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          content: Text(
            'Anda sudah memberikan hak suara pada ${_activeElectionName ?? "pemilihan ini"}. '
            'Suara Anda telah dikunci dan tidak dapat diubah; hash-nya dicatat pada ledger blockchain untuk audit.',
            style: const TextStyle(fontSize: 13.5, height: 1.4, color: Color(0xFF334155)),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              ),
              child: const Text('Tutup', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      _resetTab();
      return;
    }

    // 2. CEK APAKAH SUDAH MENDAFTARKAN WAJAH BIOMETRIK
    if (!_faceVerified) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 28),
              SizedBox(width: 10),
              Expanded(
                child: Text('Wajah Belum Terdaftar', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          content: const Text(
            'Untuk memastikan keaslian suara dan mencegah kecurangan, Anda wajib mendaftarkan biometrik wajah Anda terlebih dahulu sebelum mencoblos.',
            style: TextStyle(fontSize: 13.5, height: 1.4, color: Color(0xFF334155)),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _resetTab();
              },
              child: const Text('Nanti', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _resetTab();
                AppLoading.navigateTo(
                  context,
                  FaceEnrollmentScreen(
                    voterName: _voterName,
                    nik: _nik,
                  ),
                  message: 'Menyiapkan Perekaman Wajah...',
                ).then((_) => _loadVoterData());
              },
              icon: const Icon(Icons.face_retouching_natural_rounded, size: 18),
              label: const Text('Daftarkan Wajah Sekarang', style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
            ),
          ],
        ),
      );
      return;
    }

    // 3. HAK SUARA ADA & WAJAH TERDAFTAR -> WAJIB VERIFIKASI WAJAH SEBELUM PILIH
    _verifyFaceBeforeVoting();
  }

  /// Verifikasi Wajah Wajib Sebelum Membuka Bilik Suara
  /// Jika COCOK: Bilik suara terbuka, pemilih boleh mencoblos.
  /// Jika TIDAK COCOK: Akses memilih DITOLAK (Ga boleh pilih).
  Future<void> _verifyFaceBeforeVoting() async {
    final bool? proceed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 20),
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.face_retouching_natural_rounded, size: 40, color: Color(0xFFDC2626)),
            ),
            const SizedBox(height: 16),
            const Text(
              'Verifikasi Wajah Sebelum Memilih',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0F172A),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Halo ${_voterName.isEmpty ? "Warga" : _voterName}, demi integritas pemilu desa, silakan ambil foto selfie wajah Anda sekarang untuk dicocokkan dengan data biometrik yang didaftarkan pada NIK ${_nik.isEmpty ? "-" : _nik}.',
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF475569),
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.shield_outlined, size: 20, color: Color(0xFF2563EB)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '• Wajah Cocok: Bilik suara dibuka & boleh memilih.\n• Wajah Beda: Akses diblokir (tidak boleh memilih).',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      side: BorderSide(color: Colors.grey.shade300),
                    ),
                    child: const Text('Batal', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.camera_alt_rounded, size: 18),
                    label: const Text('Buka Kamera Selfie', style: TextStyle(fontWeight: FontWeight.w800)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 2,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (proceed != true || !mounted) {
      _resetTab();
      return;
    }

    // Tangkap rangkaian frame aktif langsung dari kamera untuk cegah pemalsuan foto/layar HP
    final capture = await captureBiometricLiveness(context);
    if (!mounted) return;

    if (capture.statusCode == 401 || capture.statusCode == 403) {
      await _handleAuthExpired(capture.error);
      return;
    }

    if (capture.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memindai kamera: ${capture.error}'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      _resetTab();
      return;
    }

    if (capture.result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pemindaian wajah dibatalkan. Anda belum dapat membuka bilik suara.'),
          backgroundColor: Color(0xFF64748B),
        ),
      );
      _resetTab();
      return;
    }

    if (!mounted) return;
    AppLoading.show(context, message: 'Memverifikasi Keaktifan 3D & Biometrik Wajah...');
    final verifyRes = await ApiService.verifyFace(
      capture.result!.previewBase64,
      livenessFrames: capture.result!.frames,
      challengeToken: capture.result!.challengeToken,
    );
    AppLoading.hide();

    if (!mounted) return;

    if (verifyRes['statusCode'] == 401 || verifyRes['statusCode'] == 403) {
      await _handleAuthExpired(verifyRes['message']?.toString());
      return;
    }

    if (verifyRes['success'] != true) {
      final String errMsg = verifyRes['message']?.toString() ?? 'Terjadi gangguan saat memverifikasi wajah.';
      HapticFeedback.mediumImpact();
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Row(
            children: [
              Icon(Icons.error_outline_rounded, color: Color(0xFFF59E0B), size: 28),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Pemindaian Belum Berhasil',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                ),
              ),
            ],
          ),
          content: Text(
            errMsg,
            style: const TextStyle(fontSize: 13.5, height: 1.4, color: Color(0xFF334155)),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _resetTab();
                if (verifyRes['statusCode'] == 400) {
                  _loadVoterData();
                }
              },
              child: const Text('Tutup', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _verifyFaceBeforeVoting();
              },
              icon: const Icon(Icons.camera_alt_rounded, size: 16),
              label: const Text('Scan Ulang', style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      );
      return;
    }

    final isMatch = verifyRes['data']?['match'] == true;
    final double similarityScore = ((verifyRes['data']?['similarity_score'] ?? 0.0) as num).toDouble();
    final int scorePercent = (similarityScore * 100).clamp(0, 100).toInt();

    if (isMatch) {
      // WAJAH COCOK -> BOLEH PILIH!
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Wajah Cocok ($scorePercent% kesesuaian)! Silakan berikan suara Anda.'),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );

      // Buka lembar surat suara e-voting
      _showVotingBallotSheet();
    } else {
      // WAJAH TIDAK COCOK -> GA BOLEH PILIH!
      HapticFeedback.heavyImpact();
      _resetTab();

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Row(
            children: [
              Icon(Icons.gpp_bad_rounded, color: Color(0xFFDC2626), size: 28),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Verifikasi Wajah GAGAL!',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFFDC2626)),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Wajah yang dipindai TIDAK COCOK ($scorePercent% kesesuaian) dengan data biometrik yang didaftarkan pada NIK ${_nik.isEmpty ? "-" : _nik}.',
                style: const TextStyle(fontSize: 13.5, height: 1.4, color: Color(0xFF1E293B)),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.lock_person_rounded, color: Color(0xFFDC2626), size: 22),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Akses bilik suara DIBLOKIR. Anda tidak diizinkan memilih demi keamanan & kejujuran pemilu.',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF991B1B)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              ),
              child: const Text('Tutup', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    }
  }

  void _resetTab() {
    if (mounted) {
      setState(() => _currentTabIndex = 0);
    }
  }

  void _showCandidatesSheet() async {
    setState(() => _currentTabIndex = 1);
    String? fetchError;
    final Map<int, List<Map<String, dynamic>>> candidatesByElection = {};
    final List<Map<String, dynamic>> sessions = List<Map<String, dynamic>>.from(_activeElections);

    if (sessions.isEmpty) {
      fetchError = _electionError
          ? (_loadError ?? 'Gagal memuat sesi pemilihan dari server.')
          : 'Belum ada sesi pemilihan yang sedang aktif saat ini.';
    } else {
      AppLoading.show(context, message: 'Memuat Daftar Kandidat...');
      final results = await Future.wait(
        sessions.map((el) {
          final int elId = (el['id'] as num).toInt();
          return ApiService.getCandidates(electionId: elId).then((res) => MapEntry(elId, res));
        }),
      );
      AppLoading.hide();

      if (!mounted) return;

      int successCount = 0;
      String? firstError;
      for (final entry in results) {
        final res = entry.value;
        if (res['success'] == true && res['data'] is List) {
          successCount++;
          final activeCands = (res['data'] as List)
              .whereType<Map>()
              .map((c) => Map<String, dynamic>.from(c))
              .where((c) => c['status'] == null || c['status'] == 'active')
              .toList()
            ..sort((a, b) => ((a['candidate_number'] as num?)?.toInt() ?? 0)
                .compareTo((b['candidate_number'] as num?)?.toInt() ?? 0));
          candidatesByElection[entry.key] = activeCands;
        } else {
          firstError ??= res['message']?.toString();
          candidatesByElection[entry.key] = [];
        }
      }
      if (successCount == 0 && firstError != null) {
        fetchError = firstError;
      }
    }

    final int totalCandidatesCount = candidatesByElection.values.fold(0, (sum, list) => sum + list.length);
    int? filterElectionId;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final List<Map<String, dynamic>> displayedSessions = filterElectionId == null
              ? sessions
              : sessions.where((el) => (el['id'] as num?)?.toInt() == filterElectionId).toList();

          return Container(
            height: MediaQuery.of(context).size.height * 0.85,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              children: [
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDC2626).withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.people_alt_rounded, color: Color(0xFFDC2626), size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Daftar Kandidat',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            sessions.isEmpty
                                ? 'Belum ada sesi pemilihan aktif'
                                : '$totalCandidatesCount kandidat dari ${sessions.length} sesi yang sedang aktif',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (sessions.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _buildSessionFilterChip(
                          label: 'Semua Sesi (${sessions.length})',
                          selected: filterElectionId == null,
                          onTap: () => setSheetState(() => filterElectionId = null),
                        ),
                        const SizedBox(width: 8),
                        ...sessions.map((el) {
                          final int elId = (el['id'] as num).toInt();
                          final String elName = el['name']?.toString() ?? 'Sesi #$elId';
                          final int count = candidatesByElection[elId]?.length ?? 0;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _buildSessionFilterChip(
                              label: 'Sesi: $elName ($count)',
                              selected: filterElectionId == elId,
                              onTap: () => setSheetState(() => filterElectionId = elId),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),
                Expanded(
                  child: fetchError != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.cloud_off_rounded, size: 52, color: Color(0xFFDC2626)),
                                const SizedBox(height: 12),
                                Text(
                                  fetchError,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        )
                      : totalCandidatesCount == 0
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.person_search_rounded, size: 56, color: Colors.grey.shade300),
                              const SizedBox(height: 12),
                              const Text(
                                'Belum ada data kandidat resmi pada sesi aktif.',
                                style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          itemCount: displayedSessions.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 20),
                          itemBuilder: (_, secIdx) {
                            final el = displayedSessions[secIdx];
                            final int elId = (el['id'] as num).toInt();
                            final String elName = el['name']?.toString() ?? 'Sesi #$elId';
                            final String? elDesc = el['description']?.toString().trim();
                            final String? schedule = _formatScheduleText(
                              el['start_at']?.toString(),
                              el['end_at']?.toString(),
                            );
                            final bool elVoted = _votedByElection[elId] == true;
                            final List<Map<String, dynamic>> elCandidates = candidatesByElection[elId] ?? [];

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Header Pemisah per Sesi Pemilihan
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 4,
                                            height: 18,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFDC2626),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'Sesi: $elName',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w900,
                                                color: Color(0xFF0F172A),
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFDCFCE7),
                                              borderRadius: BorderRadius.circular(999),
                                            ),
                                            child: const Text(
                                              'AKTIF',
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFF15803D),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: elVoted ? const Color(0xFF10B981) : const Color(0xFFDC2626),
                                              borderRadius: BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              elVoted ? 'Sudah Coblos' : 'Belum Coblos',
                                              style: const TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (elDesc != null && elDesc.isNotEmpty) ...[
                                        const SizedBox(height: 5),
                                        Text(
                                          elDesc,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569)),
                                        ),
                                      ],
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          const Icon(Icons.schedule_rounded, size: 13, color: Color(0xFF64748B)),
                                          const SizedBox(width: 5),
                                          Expanded(
                                            child: Text(
                                              schedule ?? 'Sedang berlangsung (${elCandidates.length} kandidat)',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                            ),
                                          ),
                                          if (!elVoted && elCandidates.isNotEmpty)
                                            InkWell(
                                              onTap: () {
                                                Navigator.pop(sheetCtx);
                                                _selectElection(el);
                                                _openBilikSuara();
                                              },
                                              borderRadius: BorderRadius.circular(8),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFFEF2F2),
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(color: const Color(0xFFFCA5A5)),
                                                ),
                                                child: const Text(
                                                  'Coblos Sesi Ini →',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: Color(0xFFDC2626),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                if (elCandidates.isEmpty)
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                    ),
                                    child: const Text(
                                      'Belum ada kandidat terdaftar pada sesi ini.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                                    ),
                                  )
                                else
                                  ...elCandidates.asMap().entries.map((candEntry) {
                                    final int idx = candEntry.key;
                                    final Map<String, dynamic> c = candEntry.value;
                                    final num = c['candidate_number'] ?? (idx + 1);
                                    final name = c['name']?.toString() ?? 'Kandidat #$num';
                                    final vision = (c['vision']?.toString().trim().isNotEmpty == true)
                                        ? c['vision'].toString().trim()
                                        : 'Belum ada visi terlampir.';
                                    final mission = c['mission']?.toString().trim() ?? '';
                                    final photoBytes = _decodePhoto(c['photo']);

                                    return Container(
                                      margin: EdgeInsets.only(bottom: idx == elCandidates.length - 1 ? 0 : 10),
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: const Color(0xFFE2E8F0)),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.03),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          // Metadata Sesi (serupa dengan Admin Web)
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFF1F5F9),
                                                    borderRadius: BorderRadius.circular(999),
                                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      const Icon(
                                                        Icons.calendar_today_rounded,
                                                        size: 10,
                                                        color: Color(0xFFDC2626),
                                                      ),
                                                      const SizedBox(width: 5),
                                                      Flexible(
                                                        child: Text(
                                                          'Sesi: $elName',
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: const TextStyle(
                                                            fontSize: 10.5,
                                                            fontWeight: FontWeight.w700,
                                                            color: Color(0xFF334155),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                'NOMOR URUT $num',
                                                style: const TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: 0.4,
                                                  color: Color(0xFFDC2626),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Stack(
                                                clipBehavior: Clip.none,
                                                children: [
                                                  ClipRRect(
                                                    borderRadius: BorderRadius.circular(12),
                                                    child: photoBytes != null
                                                        ? Image.memory(
                                                            photoBytes,
                                                            width: 56,
                                                            height: 56,
                                                            fit: BoxFit.cover,
                                                          )
                                                        : Container(
                                                            width: 56,
                                                            height: 56,
                                                            color: const Color(0xFFFEE2E2),
                                                            alignment: Alignment.center,
                                                            child: const Icon(
                                                              Icons.person_rounded,
                                                              color: Color(0xFFDC2626),
                                                              size: 30,
                                                            ),
                                                          ),
                                                  ),
                                                  Positioned(
                                                    right: -5,
                                                    bottom: -5,
                                                    child: Container(
                                                      width: 22,
                                                      height: 22,
                                                      decoration: BoxDecoration(
                                                        color: const Color(0xFFDC2626),
                                                        shape: BoxShape.circle,
                                                        border: Border.all(color: Colors.white, width: 2),
                                                      ),
                                                      alignment: Alignment.center,
                                                      child: Text(
                                                        '$num',
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontWeight: FontWeight.w900,
                                                          fontSize: 10.5,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(width: 14),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      name,
                                                      style: const TextStyle(
                                                        fontSize: 15,
                                                        fontWeight: FontWeight.w800,
                                                        color: Color(0xFF0F172A),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      'Visi: $vision',
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        color: Color(0xFF475569),
                                                        height: 1.35,
                                                      ),
                                                    ),
                                                    if (mission.isNotEmpty) ...[
                                                      const SizedBox(height: 3),
                                                      Text(
                                                        'Misi: $mission',
                                                        style: const TextStyle(
                                                          fontSize: 11.5,
                                                          color: Color(0xFF64748B),
                                                          height: 1.35,
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  }),
                              ],
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
    _resetTab();
  }

  Widget _buildSessionFilterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFDC2626) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? const Color(0xFFDC2626) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  void _showVotingBallotSheet() async {
    AppLoading.show(context, message: 'Menyiapkan Bilik Suara...');
    final res = await ApiService.getCandidates(electionId: _activeElectionId);
    AppLoading.hide();

    if (!mounted) return;

    final String? fetchError = res['success'] == true
        ? null
        : (res['message']?.toString() ?? 'Gagal memuat daftar kandidat dari server.');
    final rawCandidates = (res['success'] == true && res['data'] is List) ? res['data'] as List : [];
    final candidates = rawCandidates
        .where((c) => c is Map && (c['status'] == null || c['status'] == 'active'))
        .toList();
    final String sessionTitle = _activeElectionName ?? 'Pemilihan Aktif';
    final String? scheduleText = _formatScheduleText(_activeElectionStartAt, _activeElectionEndAt);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        height: MediaQuery.of(context).size.height * 0.82,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(Icons.how_to_vote_rounded, color: Color(0xFFDC2626), size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Surat Suara Digital (E-Voting)',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                      ),
                      Text(
                        'Pilih kandidat untuk sesi: $sessionTitle',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFEF2F2), Color(0xFFFFF7ED)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: const BoxDecoration(
                      color: Color(0xFFDC2626),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.campaign_rounded, color: Colors.white, size: 16),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'PEMILIHAN SESI AKTIF',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: Color(0xFFB91C1C),
                          ),
                        ),
                        Text(
                          sessionTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF7F1D1D),
                          ),
                        ),
                        if (scheduleText != null)
                          Text(
                            scheduleText,
                            style: const TextStyle(fontSize: 10.5, color: Color(0xFF991B1B)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 14),
            Expanded(
              child: fetchError != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          fetchError,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w600),
                        ),
                      ),
                    )
                  : candidates.isEmpty
                  ? const Center(
                      child: Text('Tidak ada kandidat aktif untuk dicoblos.'),
                    )
                  : ListView.separated(
                      itemCount: candidates.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 14),
                      itemBuilder: (ctx, idx) {
                        final c = candidates[idx];
                        final int candidateNo = ((c['candidate_number'] ?? (idx + 1)) as num).toInt();
                        final String name = c['name']?.toString() ?? 'Kandidat #$candidateNo';
                        final String? vision = c['vision']?.toString().trim();
                        final int candidateId = (c['id'] as num).toInt();
                        final int electionId = _activeElectionId ?? ((c['election_id'] ?? 1) as num).toInt();
                        final photoBytes = _decodePhoto(c['photo']);

                        return Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: photoBytes != null
                                        ? Image.memory(
                                            photoBytes,
                                            width: 56,
                                            height: 56,
                                            fit: BoxFit.cover,
                                          )
                                        : Container(
                                            width: 56,
                                            height: 56,
                                            color: const Color(0xFFFEE2E2),
                                            alignment: Alignment.center,
                                            child: const Icon(Icons.person_rounded, color: Color(0xFFDC2626), size: 30),
                                          ),
                                  ),
                                  Positioned(
                                    right: -6,
                                    bottom: -6,
                                    child: Container(
                                      width: 24,
                                      height: 24,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFDC2626),
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 2),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        '$candidateNo',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      (vision != null && vision.isNotEmpty)
                                          ? vision
                                          : 'Calon Geuchik Gampong',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), height: 1.3),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                onPressed: () {
                                  _confirmCastVote(
                                    sheetCtx: sheetCtx,
                                    electionId: electionId,
                                    electionName: sessionTitle,
                                    candidateId: candidateId,
                                    candidateName: name,
                                    candidateNumber: candidateNo,
                                  );
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFDC2626),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                ),
                                child: const Text('COBLOS', style: TextStyle(fontWeight: FontWeight.w900)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
    _resetTab();
  }

  void _confirmCastVote({
    required BuildContext sheetCtx,
    required int electionId,
    required String electionName,
    required int candidateId,
    required String candidateName,
    required int candidateNumber,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Konfirmasi Pilihan Anda', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'SESI PEMILIHAN',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: Color(0xFFB91C1C),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    electionName,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF7F1D1D)),
                  ),
                  const Divider(height: 14, color: Color(0xFFFECACA)),
                  Text(
                    'Kandidat No. $candidateNumber: $candidateName',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Anda akan mencoblos pada sesi "$electionName". Pilihan Anda akan di-hash secara kriptografis dan dicatat ke Blockchain Ethereum (tidak dapat diubah). Lanjutkan?',
              style: const TextStyle(fontSize: 13, height: 1.4, color: Color(0xFF334155)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx); // Tutup dialog konfirmasi

              AppLoading.show(context, message: 'Mencatat Suara ke Blockchain...');
              final voteRes = await ApiService.castVote(
                electionId: electionId,
                candidateId: candidateId,
              );
              AppLoading.hide();

              if (!mounted) return;

              if (voteRes['success'] == true) {
                if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                final bcStatus = voteRes['data']?['blockchain_status']?.toString() ?? 'pending';
                final txHash = voteRes['data']?['transaction_hash']?.toString();
                await _loadVoterData();
                if (!mounted) return;
                final bool isConfirmed = bcStatus == 'confirmed';
                final bool isPending = bcStatus == 'pending';
                final String shortTx =
                    (txHash != null && txHash.length > 14) ? '${txHash.substring(0, 12)}...' : (txHash ?? '');
                final String detailText = isConfirmed
                    ? 'Surat suara Anda untuk sesi "$electionName" berhasil dicatat ke database dan TERVERIFIKASI on-chain di Blockchain Ethereum${shortTx.isNotEmpty ? " (Tx: $shortTx)" : ""}.'
                    : isPending
                        ? 'Surat suara Anda untuk sesi "$electionName" tersimpan di database dan sedang menunggu konfirmasi blok smart contract Blockchain Ethereum (Pending Audit).'
                        : 'Surat suara Anda untuk sesi "$electionName" berhasil dicatat di database pemilihan, namun smart contract blockchain belum aktif/tersinkronisasi saat ini (akan disinkronkan panitia).';
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Coblosan berhasil dicatat pada sesi "$electionName"!'),
                    backgroundColor: (isConfirmed || isPending) ? const Color(0xFF10B981) : const Color(0xFFD97706),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                showDialog(
                  context: context,
                  builder: (ctx2) => AlertDialog(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    title: Row(
                      children: [
                        Icon(
                          isConfirmed
                              ? Icons.verified_rounded
                              : (isPending ? Icons.check_circle_rounded : Icons.info_outline_rounded),
                          color: (isConfirmed || isPending)
                              ? const Color(0xFF10B981)
                              : const Color(0xFFD97706),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isConfirmed
                                ? 'Coblosan Terverifikasi!'
                                : (isPending ? 'Coblosan Diterima (Pending Chain)' : 'Suara Tersimpan Off-Chain'),
                          ),
                        ),
                      ],
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.how_to_vote_rounded, size: 16, color: Color(0xFF047857)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Sesi: $electionName',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF065F46),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(detailText),
                      ],
                    ),
                    actions: [
                      ElevatedButton(
                        onPressed: () => Navigator.pop(ctx2),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: (isConfirmed || isPending)
                              ? const Color(0xFF10B981)
                              : const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Selesai'),
                      ),
                    ],
                  ),
                );
              } else {
                final statusCode = voteRes['statusCode'];
                if (statusCode == 401) {
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                  await _handleAuthExpired(voteRes['message']?.toString());
                  return;
                }
                if (statusCode == 403 || statusCode == 409) {
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                  await _loadVoterData();
                  if (!mounted) return;
                }
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(voteRes['message'] ?? 'Gagal mengirimkan suara.'),
                    backgroundColor: const Color(0xFFDC2626),
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Ya, Coblos Sekarang'),
          ),
        ],
      ),
    );
  }

  void _showProfileSheet() async {
    setState(() => _currentTabIndex = 3);
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 18),
              Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  color: Color(0xFFFEF2F2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.person_rounded, color: Color(0xFFDC2626), size: 36),
              ),
              const SizedBox(height: 12),
              Text(
                _voterName,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF0F172A)),
              ),
              if (_nik.isNotEmpty)
                Text('NIK: $_nik', style: const TextStyle(color: Color(0xFF64748B), fontSize: 13)),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Column(
                      children: [
                        Icon(
                          _faceVerified ? Icons.verified_user_rounded : Icons.gpp_maybe_rounded,
                          color: _faceVerified ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                          size: 24,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _faceVerified ? 'Wajah Siap' : 'Belum Foto',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    Container(width: 1, height: 28, color: const Color(0xFFCBD5E1)),
                    Column(
                      children: [
                        Icon(
                          _hasVoted ? Icons.how_to_vote_rounded : Icons.pending_actions_rounded,
                          color: _hasVoted ? const Color(0xFF10B981) : const Color(0xFFDC2626),
                          size: 24,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _hasVoted ? 'Sudah Coblos' : 'Belum Coblos',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _logout();
                },
                icon: const Icon(Icons.logout_rounded, color: Color(0xFFDC2626)),
                label: const Text('Keluar dari Akun', style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFDC2626)),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    _resetTab();
  }

  Widget _buildNavItem({
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: isSelected ? const Color(0xFFDC2626) : const Color(0xFF94A3B8),
                size: 21,
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: isSelected ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                    fontSize: 10,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16.0),
          child: Image.asset(
            'assets/images/logo.png',
            height: 36,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => const Icon(
              Icons.how_to_vote_rounded,
              color: AppTheme.primaryColor,
            ),
          ),
        ),
        leadingWidth: 52,
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'GEUCHIK ELECTION',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: Color(0xFF111827),
            ),
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: const Color(0xFFE5E7EB),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.bar_chart_rounded, color: Color(0xFFDC2626)),
            tooltip: 'Hitung Cepat',
            onPressed: () {
              AppLoading.navigateTo(
                context,
                QuickCountScreen(electionId: _activeElectionId),
                message: 'Membuka Hitung Cepat...',
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings_ethernet_rounded, color: Color(0xFF6B7280)),
            tooltip: 'Pengaturan IP Server',
            onPressed: () => ServerConfigSheet.show(context),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF6B7280)),
            tooltip: 'Segarkan',
            onPressed: _loadVoterData,
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded, color: Color(0xFF6B7280)),
            tooltip: 'Keluar',
            onPressed: _logout,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.primaryColor))
          : RefreshIndicator(
              onRefresh: _loadVoterData,
              color: AppTheme.primaryColor,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20.0, 16.0, 20.0, 24.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header greeting
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: const Color(0xFFDC2626).withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.person_rounded,
                            color: Color(0xFFDC2626),
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Selamat Datang,',
                                style: TextStyle(color: Color(0xFF6B7280), fontSize: 13),
                              ),
                              Text(
                                _voterName,
                                style: const TextStyle(
                                  color: Color(0xFF111827),
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              if (_nik.isNotEmpty)
                                Text(
                                  'NIK: $_nik',
                                  style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // =========================================================
                    // KARTU HERO BANNER VEKTOR: MELENGKUNG DI ATAS
                    // ("assets/images/vector.jpg")
                    // =========================================================
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(32), // Melengkung elegan di atas
                          bottom: Radius.circular(20),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.1),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(32),
                          bottom: Radius.circular(20),
                        ),
                        child: Stack(
                          children: [
                            // Gambar vector.jpg
                            Image.asset(
                              'assets/images/vector.jpg',
                              width: double.infinity,
                              height: 185,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => Container(
                                height: 185,
                                color: const Color(0xFFDC2626),
                                alignment: Alignment.center,
                                child: const Icon(Icons.how_to_vote_rounded, color: Colors.white, size: 54),
                              ),
                            ),
                            // Gradient overlay halus
                            Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.15),
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.8),
                                    ],
                                    stops: const [0.0, 0.45, 1.0],
                                  ),
                                ),
                              ),
                            ),
                            // Badge Status Pemilu di Kiri Atas
                            Positioned(
                              top: 14,
                              left: 14,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 195),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.55),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 13),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          _activeElectionName != null && _activeElectionName!.isNotEmpty
                                              ? 'Sesi: ${_activeElectionName!}'
                                              : 'Pemilu Gampong',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            // Badge Blockchain di Kanan Atas
                            Positioned(
                              top: 14,
                              right: 14,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDC2626),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.shield_rounded, color: Colors.white, size: 12),
                                    SizedBox(width: 4),
                                    Text(
                                      'Audit Blockchain',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // Teks Judul & Subtitle di Bawah Kartu
                            Positioned(
                              left: 16,
                              right: 16,
                              bottom: 14,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    'Bilik Suara Gampong Digital',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -0.2,
                                      shadows: [
                                        Shadow(color: Colors.black87, blurRadius: 6, offset: Offset(0, 2)),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Gunakan hak suara Anda dengan aman, jujur & terverifikasi biometrik.',
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.9),
                                      fontSize: 11,
                                      shadows: const [
                                        Shadow(color: Colors.black87, blurRadius: 4, offset: Offset(0, 1)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Banner jika belum rekam muka
                    if (!_faceVerified) ...[
                      GestureDetector(
                        onTap: () {
                          AppLoading.navigateTo(
                            context,
                            FaceEnrollmentScreen(
                              voterName: _voterName,
                              nik: _nik,
                            ),
                            message: 'Membuka Modul Wajah...',
                          ).then((_) => _loadVoterData());
                        },
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFEF2F2), Color(0xFFFEE2E2)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFFCA5A5)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFDC2626),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.face_retouching_natural_rounded, color: Colors.white, size: 24),
                              ),
                              const SizedBox(width: 14),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Wajah Belum Terdaftar!',
                                      style: TextStyle(
                                        color: Color(0xFF991B1B),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      'Ketuk di sini untuk mendaftarkan foto wajah Anda agar bisa mencoblos.',
                                      style: TextStyle(color: Color(0xFFB91C1C), fontSize: 12, height: 1.3),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFFDC2626), size: 16),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],

                    if (_loadError != null) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.wifi_off_rounded, color: Color(0xFFD97706), size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _loadError!,
                                style: const TextStyle(color: Color(0xFF92400E), fontSize: 12, height: 1.35),
                              ),
                            ),
                            TextButton(
                              onPressed: _loadVoterData,
                              child: const Text('Coba Lagi', style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Pemilih Sesi Aktif (muncul jika ada >1 sesi aktif bersamaan)
                    if (_activeElections.length > 1) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.layers_rounded, size: 16, color: Color(0xFFDC2626)),
                                const SizedBox(width: 6),
                                Text(
                                  'Pilih Sesi Pemilihan Aktif (${_activeElections.length} Sesi)',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _activeElections.map((el) {
                                final int? elId = (el['id'] as num?)?.toInt();
                                final String elName = el['name']?.toString() ?? 'Sesi #$elId';
                                final bool isSelected = elId != null && elId == _activeElectionId;
                                final bool elVoted = elId != null && _votedByElection[elId] == true;
                                return InkWell(
                                  onTap: () => _selectElection(el),
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: isSelected ? const Color(0xFFDC2626) : Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: isSelected ? const Color(0xFFDC2626) : const Color(0xFFCBD5E1),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          elVoted ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                                          size: 14,
                                          color: isSelected
                                              ? Colors.white
                                              : (elVoted ? const Color(0xFF10B981) : const Color(0xFFDC2626)),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          elName,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: isSelected ? Colors.white : const Color(0xFF1E293B),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: isSelected
                                                ? Colors.white.withValues(alpha: 0.22)
                                                : (elVoted
                                                    ? const Color(0xFFDCFCE7)
                                                    : const Color(0xFFFEE2E2)),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            elVoted ? 'Sudah' : 'Belum',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: isSelected
                                                  ? Colors.white
                                                  : (elVoted ? const Color(0xFF15803D) : const Color(0xFFB91C1C)),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Notifikasi Sesi Pemilihan & Coblos
                    if (_activeElectionId != null) ...[
                      InkWell(
                        onTap: _openBilikSuara,
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _hasVoted ? const Color(0xFFF0FDF4) : const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _hasVoted ? const Color(0xFF86EFAC) : const Color(0xFFFCD34D),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: _hasVoted ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  _hasVoted ? Icons.notifications_active_rounded : Icons.campaign_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _hasVoted
                                          ? 'Sudah Mencoblos • Sesi ${_activeElectionName ?? "-"}'
                                          : 'Notifikasi Coblos • Sesi ${_activeElectionName ?? "-"}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: _hasVoted ? const Color(0xFF065F46) : const Color(0xFF92400E),
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _hasVoted
                                          ? 'Hak suara Anda untuk sesi "${_activeElectionName ?? "-"}" telah tercatat dan dikunci.'
                                          : 'Anda belum mencoblos pada sesi "${_activeElectionName ?? "-"}". Ketuk untuk masuk Bilik Suara.',
                                      style: TextStyle(
                                        color: _hasVoted ? const Color(0xFF047857) : const Color(0xFFB45309),
                                        fontSize: 11.5,
                                        height: 1.35,
                                      ),
                                    ),
                                    if (_formatScheduleText(_activeElectionStartAt, _activeElectionEndAt) != null) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        _formatScheduleText(_activeElectionStartAt, _activeElectionEndAt)!,
                                        style: TextStyle(
                                          color: _hasVoted ? const Color(0xFF059669) : const Color(0xFF92400E),
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (!_hasVoted) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDC2626),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Text(
                                    'Coblos',
                                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Banner Hasil Quick Count (muncul otomatis jika dirilis panitia)
                    if (_quickCountData != null && _quickCountData!['results_visible'] == true) ...[
                      Builder(
                        builder: (context) {
                          final qcResults = (_quickCountData!['results'] is List)
                              ? (_quickCountData!['results'] as List)
                                  .whereType<Map>()
                                  .map((e) => Map<String, dynamic>.from(e))
                                  .toList()
                              : <Map<String, dynamic>>[];
                          qcResults.sort((a, b) =>
                              ((b['vote_count'] as num?)?.toInt() ?? 0)
                                  .compareTo((a['vote_count'] as num?)?.toInt() ?? 0));
                          final leader = qcResults.isNotEmpty ? qcResults.first : null;
                          final qcVoted = (_quickCountData!['total_voted'] as num?)?.toInt() ?? 0;
                          final qcVoters = (_quickCountData!['total_voters'] as num?)?.toInt();
                          final qcRate = (_quickCountData!['participation_rate'] as num?)?.toDouble() ?? 0.0;

                          return InkWell(
                            onTap: () {
                              AppLoading.navigateTo(
                                context,
                                QuickCountScreen(electionId: _activeElectionId),
                                message: 'Membuka Hitung Cepat...',
                              );
                            },
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.all(15),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.45), width: 1.4),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF10B981).withValues(alpha: 0.08),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFECFDF5),
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.bar_chart_rounded, size: 13, color: Color(0xFF059669)),
                                            SizedBox(width: 4),
                                            Text(
                                              'QUICK COUNT DIRILIS PANITIA',
                                              style: TextStyle(
                                                color: Color(0xFF059669),
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Spacer(),
                                      const Text(
                                        'Lihat Detail →',
                                        style: TextStyle(
                                          color: Color(0xFFDC2626),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    leader != null
                                        ? 'Unggul Sementara: No. ${leader['candidate_number']} ${leader['name']} (${leader['vote_count']} suara · ${leader['percentage']}%)'
                                        : 'Hasil perolehan suara sudah tersedia untuk dipantau.',
                                    style: const TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    qcVoters != null
                                        ? 'Total masuk: $qcVoted dari $qcVoters DPT (${qcRate.toStringAsFixed(1)}%)'
                                        : 'Total suara masuk: $qcVoted',
                                    style: const TextStyle(color: Color(0xFF64748B), fontSize: 11.5),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Kartu Status Pemilihan
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFDC2626), Color(0xFF991B1B)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x4DDC2626),
                            blurRadius: 16,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.how_to_vote_rounded, color: Colors.white, size: 32),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Status Hak Suara',
                                  style: TextStyle(color: Colors.white70, fontSize: 13),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _activeElectionId == null
                                      ? (_electionError ? 'Gagal Memuat Sesi' : 'Belum Ada Pemilihan')
                                      : (_hasVoted ? 'Sudah Memilih ✓' : 'Belum Memilih'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                if (_activeElectionName != null && _activeElectionName!.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    'Sesi: ${_activeElectionName!}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                                if (_activeElectionDescription != null &&
                                    _activeElectionDescription!.trim().isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    _activeElectionDescription!.trim(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: _faceVerified ? const Color(0xFF10B981) : Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _faceVerified ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                                  color: Colors.white,
                                  size: 13,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _faceVerified ? 'Wajah Terdaftar' : 'Belum Scan Muka',
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 26),

                    const Text(
                      'Aksi Cepat',
                      style: TextStyle(
                        color: Color(0xFF111827),
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 14),

                    Row(
                      children: [
                        _buildActionCard(
                          context,
                          icon: Icons.face_retouching_natural_rounded,
                          title: 'Biometrik\nWajah',
                          color: _faceVerified ? const Color(0xFF10B981) : const Color(0xFFDC2626),
                          isDone: _faceVerified,
                          onTap: _openFaceModule,
                        ),
                        const SizedBox(width: 12),
                        _buildActionCard(
                          context,
                          icon: Icons.groups_2_rounded,
                          title: 'Daftar\nKandidat',
                          color: const Color(0xFFF59E0B),
                          onTap: _showCandidatesSheet,
                        ),
                        const SizedBox(width: 12),
                        _buildActionCard(
                          context,
                          icon: Icons.how_to_vote_rounded,
                          title: 'Bilik\nSuara',
                          color: const Color(0xFFDC2626),
                          onTap: _openBilikSuara,
                        ),
                      ],
                    ),

                    const SizedBox(height: 22),

                    // Info banner desa
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF5F5),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.2)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.shield_outlined, color: Color(0xFFDC2626), size: 24),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Pemilihan Digital Gampong diawasi dan dicatat langsung ke Smart Contract Blockchain Ethereum.',
                              style: TextStyle(
                                color: Color(0xFF991B1B),
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

      // =========================================================
      // BOTTOM NAVIGATION BAR MODERN & MENARIK
      // =========================================================
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(32),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 20,
                offset: const Offset(0, 4),
              ),
            ],
            border: Border.all(color: const Color(0xFFF1F5F9), width: 1.5),
          ),
          child: Row(
            children: [
              _buildNavItem(
                icon: Icons.dashboard_rounded,
                label: 'Beranda',
                isSelected: _currentTabIndex == 0,
                onTap: () => setState(() => _currentTabIndex = 0),
              ),
              _buildNavItem(
                icon: Icons.people_alt_rounded,
                label: 'Kandidat',
                isSelected: _currentTabIndex == 1,
                onTap: _showCandidatesSheet,
              ),
              // Tombol Bilik Suara Center Highlight
              GestureDetector(
                onTap: _openBilikSuara,
                child: Container(
                  width: 48,
                  height: 48,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFDC2626), Color(0xFFB91C1C)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFDC2626).withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.how_to_vote_rounded, color: Colors.white, size: 20),
                      Text(
                        'Coblos',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 8.5,
                          letterSpacing: 0.2,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _buildNavItem(
                icon: Icons.face_retouching_natural_rounded,
                label: 'Face ID',
                isSelected: _currentTabIndex == 2,
                onTap: () {
                  setState(() => _currentTabIndex = 2);
                  _openFaceModule();
                },
              ),
              _buildNavItem(
                icon: Icons.account_circle_rounded,
                label: 'Profil',
                isSelected: _currentTabIndex == 3,
                onTap: _showProfileSheet,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Color color,
    bool isDone = false,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE5E7EB)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            children: [
              Stack(
                alignment: Alignment.topRight,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: color.withAlpha(25),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: 28, color: color),
                  ),
                  if (isDone)
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(
                        color: Color(0xFF10B981),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.check, size: 12, color: Colors.white),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF374151),
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
