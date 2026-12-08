import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'network_discovery.dart';

class ApiService {
  static const int defaultPort = 8000;
  static String _serverHost = '127.0.0.1';
  static int _serverPort = defaultPort;
  static String _baseUrl = 'http://127.0.0.1:8000/api';

  static String get serverHost => _serverHost;
  static int get serverPort => _serverPort;
  static String get baseUrl => _baseUrl;
  static set baseUrl(String value) {
    _baseUrl = value;
    serverUrlNotifier.value = value;
  }

  static final ValueNotifier<String> serverUrlNotifier = ValueNotifier<String>(_baseUrl);
  static final ValueNotifier<bool> isConnectedNotifier = ValueNotifier<bool>(false);
  static bool _isInitialized = false;
  static Future<bool>? _discoveryInFlight;

  /// Decode JSON dengan aman agar error HTML/teks 500 dari proxy tidak memicu FormatException.
  static dynamic _tryDecodeJson(String body) {
    if (body.trim().isEmpty) return null;
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  static String _extractErrorMessage(dynamic data, int statusCode, String fallback) {
    if (data is Map && data['detail'] != null) {
      final detail = data['detail'];
      if (detail is String && detail.trim().isNotEmpty) return detail;
      if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        if (first is Map && first['msg'] != null) return first['msg'].toString();
      }
      return detail.toString();
    }
    if (statusCode >= 500) {
      return 'Terjadi gangguan di server ($statusCode). Silakan coba beberapa saat lagi.';
    }
    return fallback;
  }

  /// Inisialisasi awal saat aplikasi mulai berjalan
  static Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;

    final prefs = await SharedPreferences.getInstance();
    final savedHost = prefs.getString('server_host');
    final savedPort = prefs.getInt('server_port') ?? defaultPort;

    if (savedHost != null && savedHost.isNotEmpty) {
      _serverPort = savedPort;
      final isAlive = await NetworkDiscovery.testBackend(
        savedHost,
        port: savedPort,
        timeout: const Duration(milliseconds: 600),
      );
      if (isAlive) {
        _serverHost = savedHost;
        _baseUrl = 'http://$savedHost:$savedPort/api';
        serverUrlNotifier.value = _baseUrl;
        isConnectedNotifier.value = true;
        if (kDebugMode) print('[ApiService] Menggunakan server tersimpan: $_baseUrl');
        return;
      }
    }

    // Jika tidak ada host tersimpan atau server mati, jalankan auto-discovery
    await autoDiscoverServer();
  }

  /// Pindai dan temukan server secara otomatis (aman dari pemanggilan paralel)
  static Future<bool> autoDiscoverServer({Function(String status)? onProgress}) {
    if (_discoveryInFlight != null) {
      return _discoveryInFlight!;
    }
    _discoveryInFlight = _runAutoDiscover(onProgress: onProgress).whenComplete(() {
      _discoveryInFlight = null;
    });
    return _discoveryInFlight!;
  }

  static Future<bool> _runAutoDiscover({Function(String status)? onProgress}) async {
    final discoveredIp = await NetworkDiscovery.discoverServerIp(
      port: _serverPort,
      onProgress: onProgress,
    );

    if (discoveredIp != null) {
      _serverHost = discoveredIp;
      _baseUrl = 'http://$discoveredIp:$_serverPort/api';
      serverUrlNotifier.value = _baseUrl;
      isConnectedNotifier.value = true;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('server_host', discoveredIp);
      await prefs.setInt('server_port', _serverPort);

      if (kDebugMode) print('[ApiService] Server berhasil diatur ke: $_baseUrl');
      return true;
    } else {
      _serverHost = '127.0.0.1';
      _serverPort = defaultPort;
      _baseUrl = 'http://127.0.0.1:$defaultPort/api';
      serverUrlNotifier.value = _baseUrl;
      isConnectedNotifier.value = false;
      return false;
    }
  }

  /// Atur server IP manual (menyimpan host DAN port)
  static Future<bool> setCustomServer(String hostInput, {int port = defaultPort}) async {
    String cleanHost = hostInput.trim();
    if (cleanHost.startsWith('http://')) cleanHost = cleanHost.substring(7);
    if (cleanHost.startsWith('https://')) cleanHost = cleanHost.substring(8);
    if (cleanHost.endsWith('/api')) cleanHost = cleanHost.substring(0, cleanHost.length - 4);
    if (cleanHost.endsWith('/')) cleanHost = cleanHost.substring(0, cleanHost.length - 1);

    if (cleanHost.contains(':')) {
      final split = cleanHost.split(':');
      cleanHost = split[0];
      port = int.tryParse(split[1]) ?? port;
    }

    final isAlive = await NetworkDiscovery.testBackend(
      cleanHost,
      port: port,
      timeout: const Duration(milliseconds: 1200),
    );

    _serverHost = cleanHost;
    _serverPort = port;
    _baseUrl = 'http://$cleanHost:$port/api';
    serverUrlNotifier.value = _baseUrl;
    isConnectedNotifier.value = isAlive;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server_host', cleanHost);
    await prefs.setInt('server_port', port);

    return isAlive;
  }

  /// Uji apakah server aktif saat ini
  static Future<bool> testConnection() async {
    final ok = await NetworkDiscovery.testBackend(
      _serverHost,
      port: _serverPort,
      timeout: const Duration(milliseconds: 1000),
    );
    isConnectedNotifier.value = ok;
    return ok;
  }

  // --- TOKEN & DATA USER ---
  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('access_token');
  }

  static Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('access_token', token);
  }

  static Future<void> setRememberMe(bool remember) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('remember_me', remember);
  }

  static Future<bool> getRememberMe() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('remember_me') ?? true;
  }

  static Future<void> clearAuth() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('nik');
    await prefs.remove('full_name');
  }

  static Future<void> saveUserData({required String nik, required String fullName}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('nik', nik);
    await prefs.setString('full_name', fullName);
  }

  static Future<Map<String, String>> getUserData() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'nik': prefs.getString('nik') ?? '',
      'full_name': prefs.getString('full_name') ?? 'Warga Gampong',
    };
  }

  static String _connectionErrorMessage() {
    return 'Gagal terhubung ke server ($_baseUrl). Pastikan server aktif dan kabel USB atau Wi-Fi terhubung.';
  }

  // 1. Cek status NIK di DPT
  static Future<Map<String, dynamic>> checkNik(String nik) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/voters/check-nik/$nik'),
        headers: {'Content-Type': 'application/json'},
      ).timeout(const Duration(seconds: 5));

      final data = _tryDecodeJson(response.body);
      if (response.statusCode == 200 && data != null) {
        isConnectedNotifier.value = true;
        return {'success': true, 'data': data};
      } else {
        return {
          'success': false,
          'statusCode': response.statusCode,
          'message': _extractErrorMessage(data, response.statusCode, 'NIK tidak ditemukan di DPT.'),
        };
      }
    } catch (_) {
      final reconnected = await autoDiscoverServer();
      if (reconnected) {
        try {
          final retryResponse = await http.get(
            Uri.parse('$baseUrl/voters/check-nik/$nik'),
            headers: {'Content-Type': 'application/json'},
          ).timeout(const Duration(seconds: 5));
          final data = _tryDecodeJson(retryResponse.body);
          if (retryResponse.statusCode == 200 && data != null) {
            return {'success': true, 'data': data};
          } else {
            return {
              'success': false,
              'statusCode': retryResponse.statusCode,
              'message': _extractErrorMessage(data, retryResponse.statusCode, 'NIK tidak ditemukan di DPT.'),
            };
          }
        } catch (_) {}
      }
      return {'success': false, 'message': _connectionErrorMessage()};
    }
  }

  // 2. Aktivasi Akun Pemilih (Buat Password)
  static Future<Map<String, dynamic>> activateAccount({
    required String nik,
    required String fullName,
    required String password,
    bool rememberMe = true,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/voters/activate'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'nik': nik,
          'full_name': fullName,
          'password': password,
        }),
      ).timeout(const Duration(seconds: 6));

      final data = _tryDecodeJson(response.body);
      if (response.statusCode == 200 && data != null) {
        isConnectedNotifier.value = true;
        await setRememberMe(rememberMe);
        if (data['access_token'] != null) {
          await saveToken(data['access_token']);
          await saveUserData(nik: data['nik'], fullName: data['full_name']);
        }
        return {'success': true, 'data': data};
      } else {
        return {
          'success': false,
          'statusCode': response.statusCode,
          'message': _extractErrorMessage(data, response.statusCode, 'Gagal mengaktifkan akun.'),
        };
      }
    } catch (_) {
      return {'success': false, 'message': _connectionErrorMessage()};
    }
  }

  // 3. Login Pemilih
  static Future<Map<String, dynamic>> login({
    required String usernameOrNik,
    required String password,
    bool rememberMe = true,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/login'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {
          'username': usernameOrNik,
          'password': password,
        },
      ).timeout(const Duration(seconds: 6));

      final data = _tryDecodeJson(response.body);
      if (response.statusCode == 200 && data != null) {
        isConnectedNotifier.value = true;
        // Hapus data user lama dulu agar tidak terbawa jika akun baru gagal fetch profil.
        await clearAuth();
        await setRememberMe(rememberMe);
        await saveToken(data['access_token']);
        return {'success': true, 'data': data};
      } else {
        return {
          'success': false,
          'statusCode': response.statusCode,
          'message': _extractErrorMessage(data, response.statusCode, 'NIK atau kata sandi tidak sesuai.'),
        };
      }
    } catch (_) {
      return {'success': false, 'message': _connectionErrorMessage()};
    }
  }

  // 4. Ambil Profil Pemilih
  static Future<Map<String, dynamic>> getMyProfile() async {
    try {
      final token = await getToken();
      if (token == null) return {'success': false, 'statusCode': 401, 'message': 'Belum login.'};

      final response = await http.get(
        Uri.parse('$baseUrl/voters/me'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 6));

      final data = _tryDecodeJson(response.body);
      if (response.statusCode == 200 && data != null) {
        isConnectedNotifier.value = true;
        await saveUserData(nik: data['nik'], fullName: data['full_name']);
        return {'success': true, 'data': data};
      } else {
        return {
          'success': false,
          'statusCode': response.statusCode,
          'message': _extractErrorMessage(data, response.statusCode, 'Gagal memuat profil.'),
        };
      }
    } catch (_) {
      return {'success': false, 'message': _connectionErrorMessage()};
    }
  }

  // 4b. Tantangan Liveness Acak Sebelum Pendaftaran / Verifikasi Wajah
  static Future<Map<String, dynamic>> getLivenessChallenge() async {
    try {
      final token = await getToken();
      if (token == null) return {'success': false, 'statusCode': 401, 'message': 'Belum login.'};

      final response = await http.get(
        Uri.parse('$baseUrl/voters/liveness-challenge'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 6));

      final data = _tryDecodeJson(response.body);
      if (response.statusCode == 200 && data != null) {
        return {'success': true, 'data': data};
      }
      return {
        'success': false,
        'statusCode': response.statusCode,
        'message': _extractErrorMessage(data, response.statusCode, 'Gagal menyiapkan tantangan liveness.'),
      };
    } catch (_) {
      return {'success': false, 'message': _connectionErrorMessage()};
    }
  }

  // 5. Pendaftaran Wajah Sendiri (Self Face Enrollment + Liveness)
  static Future<Map<String, dynamic>> enrollFace(
    String base64Image, {
    List<String>? livenessFrames,
    String? challengeToken,
  }) async {
    try {
      final token = await getToken();
      if (token == null) return {'success': false, 'statusCode': 401, 'message': 'Belum login.'};

      final payload = <String, dynamic>{
        'face_image_base64': base64Image,
      };
      if (livenessFrames != null) {
        payload['liveness_frames'] = livenessFrames;
      }
      if (challengeToken != null) {
        payload['challenge_token'] = challengeToken;
      }

      final response = await http.post(
        Uri.parse('$baseUrl/voters/enroll-face'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 60));

      final data = _tryDecodeJson(response.body);
      if (response.statusCode == 200 && data != null) {
        return {'success': true, 'data': data};
      } else {
        return {
          'success': false,
          'statusCode': response.statusCode,
          'message': _extractErrorMessage(data, response.statusCode, 'Gagal memproses foto wajah.'),
        };
      }
    } catch (_) {
      return {'success': false, 'message': _connectionErrorMessage()};
    }
  }

  // 6. Verifikasi Wajah Sebelum Bilik Suara (+ Liveness)
  static Future<Map<String, dynamic>> verifyFace(
    String base64Image, {
    List<String>? livenessFrames,
    String? challengeToken,
  }) async {
    try {
      final token = await getToken();
      if (token == null) return {'success': false, 'statusCode': 401, 'message': 'Belum login.'};

      final payload = <String, dynamic>{
        'face_image_base64': base64Image,
      };
      if (livenessFrames != null) {
        payload['liveness_frames'] = livenessFrames;
      }
      if (challengeToken != null) {
        payload['challenge_token'] = challengeToken;
      }

      final response = await http.post(
        Uri.parse('$baseUrl/voters/verify-face'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 60));

      final data = _tryDecodeJson(response.body);
      if (response.statusCode == 200 && data != null) {
        return {'success': true, 'data': data};
      } else {
        return {
          'success': false,
          'statusCode': response.statusCode,
          'message': _extractErrorMessage(data, response.statusCode, 'Verifikasi wajah gagal.'),
        };
      }
    } catch (_) {
      return {'success': false, 'message': _connectionErrorMessage()};
    }
  }

  // 7. Ambil Daftar Kandidat (memakai endpoint publik jika belum login)
  static Future<Map<String, dynamic>> getCandidates({int? electionId}) async {
    try {
      final token = await getToken();
      final query = electionId != null ? '?election_id=$electionId' : '';
      final uri = token != null
          ? Uri.parse('$baseUrl/candidates/$query')
          : Uri.parse('$baseUrl/candidates/public-list$query');
      final headers = <String, String>{'Content-Type': 'application/json'};
      if (token != null) {
        headers['Authorization'] = 'Bearer $token';
      }

      final response = await http.get(uri, headers: headers).timeout(const Duration(seconds: 6));

      final data = _tryDecodeJson(response.body);
      if (response.statusCode == 200 && data != null) {
        return {'success': true, 'data': data};
      } else {
        return {
          'success': false,
          'statusCode': response.statusCode,
          'message': _extractErrorMessage(data, response.statusCode, 'Gagal memuat kandidat.'),
        };
      }
    } catch (_) {
      return {'success': false, 'message': _connectionErrorMessage()};
    }
  }

  // 7b. Ambil semua pemilihan yang sedang aktif (status active + dalam periode).
  static Future<Map<String, dynamic>> getActiveElections() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/elections/public'),
        headers: {'Content-Type': 'application/json'},
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode != 200) {
        return {'success': false, 'message': 'Gagal memuat jadwal pemilihan.'};
      }

      final data = _tryDecodeJson(response.body);
      if (data is! List) {
        return {'success': false, 'message': 'Format jadwal pemilihan tidak valid.'};
      }

      final now = DateTime.now().toUtc();
      final List<Map<String, dynamic>> activeList = [];
      for (final item in data) {
        if (item is! Map) continue;
        if (item['status'] != 'active') continue;
        final start = DateTime.tryParse(item['start_at']?.toString() ?? '')?.toUtc();
        final end = DateTime.tryParse(item['end_at']?.toString() ?? '')?.toUtc();
        if (start == null || end == null) continue;
        if (!now.isBefore(start) && !now.isAfter(end)) {
          activeList.add(Map<String, dynamic>.from(item));
        }
      }

      return {'success': true, 'data': activeList};
    } catch (_) {
      return {'success': false, 'message': _connectionErrorMessage()};
    }
  }

  // Wrapper kompatibilitas: mengembalikan pemilihan aktif pertama (bila ada).
  static Future<Map<String, dynamic>> getActiveElection() async {
    final res = await getActiveElections();
    if (res['success'] != true) return res;
    final list = res['data'] as List;
    return {
      'success': true,
      'data': list.isNotEmpty ? Map<String, dynamic>.from(list.first as Map) : null,
    };
  }

  // 7c. Status coblos pemilih pada satu pemilihan.
  static Future<Map<String, dynamic>> getMyVoteStatus(int electionId) async {
    try {
      final token = await getToken();
      if (token == null) return {'success': false, 'statusCode': 401, 'message': 'Belum login.'};

      final response = await http.get(
        Uri.parse('$baseUrl/votes/me/status?election_id=$electionId'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 6));

      final data = _tryDecodeJson(response.body);
      if (response.statusCode == 200 && data != null) {
        return {'success': true, 'data': data};
      }
      return {
        'success': false,
        'statusCode': response.statusCode,
        'message': _extractErrorMessage(data, response.statusCode, 'Gagal memeriksa status hak suara.'),
      };
    } catch (_) {
      return {'success': false, 'message': _connectionErrorMessage()};
    }
  }

  // 7d. Ambil Hasil Hitung Cepat Publik (Quick Count)
  static Future<Map<String, dynamic>> getPublicResults({int? electionId}) async {
    try {
      final query = electionId != null ? '?election_id=$electionId' : '';
      final response = await http.get(
        Uri.parse('$baseUrl/reports/public-results$query'),
        headers: {'Content-Type': 'application/json'},
      ).timeout(const Duration(seconds: 6));

      final data = _tryDecodeJson(response.body);
      if (response.statusCode == 200 && data != null) {
        return {'success': true, 'data': data};
      }
      return {
        'success': false,
        'statusCode': response.statusCode,
        'message': _extractErrorMessage(data, response.statusCode, 'Gagal memuat hasil hitung cepat.'),
      };
    } catch (_) {
      return {'success': false, 'message': _connectionErrorMessage()};
    }
  }

  // 8. Kirim Suara ke Bilik Suara
  static Future<Map<String, dynamic>> castVote({
    required int electionId,
    required int candidateId,
  }) async {
    try {
      final token = await getToken();
      if (token == null) return {'success': false, 'statusCode': 401, 'message': 'Belum login.'};

      final response = await http.post(
        Uri.parse('$baseUrl/votes/'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'election_id': electionId,
          'candidate_id': candidateId,
        }),
      ).timeout(const Duration(seconds: 30));

      final data = _tryDecodeJson(response.body);
      if ((response.statusCode == 200 || response.statusCode == 201) && data != null) {
        return {'success': true, 'data': data};
      } else {
        return {
          'success': false,
          'statusCode': response.statusCode,
          'message': _extractErrorMessage(data, response.statusCode, 'Gagal mengirimkan suara.'),
        };
      }
    } catch (_) {
      return {'success': false, 'message': _connectionErrorMessage()};
    }
  }
}
