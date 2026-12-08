import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/api_service.dart';
import '../../core/ballot_loader.dart';
import '../../core/server_config_sheet.dart';
import '../dashboard/dashboard_screen.dart';
import '../face/face_enrollment_screen.dart';
import '../results/quick_count_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

enum NikValidationState {
  initial,        // Belum validasi NIK
  notRegistered,  // NIK tidak ada di DPT
  needActivation, // NIK ada di DPT, belum punya akun (buat password baru)
  alreadyActive,  // NIK ada di DPT, sudah punya akun (input password lama)
}

/// Kurva getar elastis (Damped Sine Oscillation)
/// Dimulai dari 0.0, bergetar bolak-balik meredup, dan dijamin kembali presisi ke 0.0
/// saat t mencapai 1.0 (override `transform` agar tidak tersangkut di 1.0 oleh Flutter base Curve).
class _ShakeCurve extends Curve {
  final int count;
  const _ShakeCurve({this.count = 4});

  @override
  double transform(double t) {
    if (t <= 0.0 || t >= 1.0) {
      return 0.0;
    }
    return math.sin(t * math.pi * 2 * count) * (1.0 - t);
  }

  @override
  double transformInternal(double t) {
    return transform(t);
  }
}

class _LoginScreenState extends State<LoginScreen> with TickerProviderStateMixin {
  final _nikController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _rememberMe = true;
  String? _errorMessage;

  NikValidationState _validationState = NikValidationState.initial;
  String? _voterFullName;

  // Controller Animasi Masuk (Framer Motion Style)
  late AnimationController _animController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  // Controller Getar saat Salah / Error (Shake Animation)
  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _animController.forward();
  }

  void _initAnimations() {
    // Animasi kemunculan halaman
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );
    _slideAnimation = Tween<Offset>(begin: const Offset(0, 0.1), end: Offset.zero).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );

    // Animasi getar ketika error
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _shakeController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _shakeController.reset();
      }
    });
    _shakeAnimation = Tween<double>(begin: 0.0, end: 14.0).animate(
      CurvedAnimation(
        parent: _shakeController,
        curve: const _ShakeCurve(count: 3),
      ),
    );
  }

  /// Memicu efek getar pada vektor & form saat terjadi kesalahan
  void _triggerErrorShake(String message) {
    // Getaran fisik di HP
    HapticFeedback.heavyImpact();

    setState(() {
      _errorMessage = message;
    });

    _shakeController.forward(from: 0.0);
  }

  @override
  void dispose() {
    _animController.dispose();
    _shakeController.dispose();
    _nikController.dispose();
    _fullNameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // 1. TAHAP PERTAMA: VALIDASI NIK DI DPT
  Future<void> _validateNik() async {
    final nik = _nikController.text.trim();
    if (nik.length != 16 || !RegExp(r'^\d+$').hasMatch(nik)) {
      _triggerErrorShake('NIK harus terdiri dari 16 digit angka sesuai KTP.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    AppLoading.show(context, message: 'Memverifikasi DPT Gampong...');
    final res = await ApiService.checkNik(nik);
    AppLoading.hide();

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });

    if (res['success'] == true) {
      final data = res['data'];
      _voterFullName = data['full_name'];

      HapticFeedback.lightImpact();

      if (data['is_account_active'] == true) {
        setState(() {
          _validationState = NikValidationState.alreadyActive;
        });
      } else {
        setState(() {
          _validationState = NikValidationState.needActivation;
        });
      }
    } else {
      _triggerErrorShake(res['message'] ?? 'NIK Anda tidak terdaftar dalam DPT Gampong.');
      setState(() {
        _validationState = NikValidationState.notRegistered;
      });
    }
  }

  // 2. TAHAP KEDUA (USER BARU): BUAT PASSWORD & AKTIVASI
  Future<void> _activateAndEnrollFace() async {
    final fullName = _fullNameController.text.trim();
    final password = _passwordController.text;
    final confirm = _confirmPasswordController.text;

    if (fullName.length < 3) {
      _triggerErrorShake('Masukkan nama lengkap sesuai KTP (minimal 3 karakter).');
      return;
    }

    if (password.length < 8) {
      _triggerErrorShake('Kata sandi minimal 8 karakter.');
      return;
    }

    if (password != confirm) {
      _triggerErrorShake('Konfirmasi kata sandi tidak cocok.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    AppLoading.show(context, message: 'Mengaktifkan Akun Pemilih...');
    final res = await ApiService.activateAccount(
      nik: _nikController.text.trim(),
      fullName: fullName,
      password: password,
      rememberMe: _rememberMe,
    );
    AppLoading.hide();

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });

    if (res['success'] == true) {
      final serverFullName = res['data']?['full_name']?.toString() ?? fullName;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Akun berhasil diaktifkan! Silakan lanjutkan dengan mendaftarkan foto wajah Anda.'),
          backgroundColor: Color(0xFF10B981),
        ),
      );

      AppLoading.navigateTo(
        context,
        FaceEnrollmentScreen(
          voterName: serverFullName,
          nik: _nikController.text.trim(),
        ),
        message: 'Menyiapkan Perekaman Wajah...',
        replace: true,
      );
    } else {
      _triggerErrorShake(res['message'] ?? 'Gagal mengaktifkan akun.');
    }
  }

  // 3. TAHAP KEDUA (USER LAMA): LOGIN DENGAN PASSWORD
  Future<void> _loginExistingUser() async {
    final password = _passwordController.text;
    if (password.isEmpty) {
      _triggerErrorShake('Masukkan kata sandi akun Anda.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    AppLoading.show(context, message: 'Memverifikasi Identitas...');
    final res = await ApiService.login(
      usernameOrNik: _nikController.text.trim(),
      password: password,
      rememberMe: _rememberMe,
    );

    if (res['success'] == true) {
      await ApiService.getMyProfile();
      AppLoading.hide();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      AppLoading.navigateTo(
        context,
        const DashboardScreen(),
        message: 'Membuka Beranda Pemilih...',
        replace: true,
      );
    } else {
      AppLoading.hide();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      _triggerErrorShake(res['message'] ?? 'Kata sandi salah. Silakan coba kembali.');
    }
  }

  void _resetNikForm() {
    setState(() {
      _validationState = NikValidationState.initial;
      _errorMessage = null;
      _fullNameController.clear();
      _passwordController.clear();
      _confirmPasswordController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    final isError = _errorMessage != null;

    return Scaffold(
      backgroundColor: const Color(0xFFFBF4EE),
      body: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // =========================================================
                // 1. HEADER ATAS: BRAND BAR + VEKTOR ILUSTRASI 3D
                // =========================================================
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Background gradien hangat natural (pastel cream)
                    Container(
                      height: 330,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFFFBF4EE),
                            Color(0xFFF8EDE3),
                            Color(0xFFF5E4D6),
                          ],
                        ),
                      ),
                    ),

                    // Ilustrasi 3D Karakter & Kotak Suara dengan Efek Getar (Shake Animation)
                    Positioned.fill(
                      top: topPadding + 28,
                      bottom: 0,
                      child: AnimatedBuilder(
                        animation: _shakeController,
                        builder: (context, child) {
                          final shakeVal = _shakeAnimation.value;
                          return Transform(
                            alignment: Alignment.bottomCenter,
                            transform: Matrix4.translationValues(shakeVal * 1.3, 0.0, 0.0)
                              ..rotateZ(shakeVal * 0.007), // Miring elastis jika salah
                            child: child,
                          );
                        },
                        child: GestureDetector(
                          onLongPress: () => ServerConfigSheet.show(context),
                          child: Image.asset(
                            'assets/images/test_grabcut.png',
                            fit: BoxFit.contain,
                            alignment: Alignment.topCenter,
                            errorBuilder: (context, error, stackTrace) => Image.asset(
                              'assets/images/login_banner.jpg',
                              fit: BoxFit.contain,
                              alignment: Alignment.topCenter,
                              errorBuilder: (context, error, stackTrace) => Image.asset(
                                'assets/images/vector.jpg',
                                fit: BoxFit.contain,
                                alignment: Alignment.topCenter,
                                errorBuilder: (context, error, stackTrace) => Center(
                                  child: Container(
                                    width: 110,
                                    height: 110,
                                    decoration: const BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.how_to_vote_rounded,
                                      size: 58,
                                      color: Color(0xFFDC2626),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ),
                    ),
                  ),

                    // Top Bar Brand: Logo & Nama Aplikasi (seperti referensi "Parcel")
                    Positioned(
                      top: topPadding + 10,
                      left: 22,
                      right: 22,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          GestureDetector(
                            onLongPress: () => ServerConfigSheet.show(context),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.08),
                                        blurRadius: 10,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.how_to_vote_rounded,
                                    size: 20,
                                    color: Color(0xFFDC2626),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                RichText(
                                  text: const TextSpan(
                                    children: [
                                      TextSpan(
                                        text: 'Geuchik',
                                        style: TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFF1E293B),
                                          letterSpacing: -0.3,
                                        ),
                                      ),
                                      TextSpan(
                                        text: 'Vote',
                                        style: TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFFDC2626),
                                          letterSpacing: -0.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Indikator Server (Rahasia tombol config jika diketuk)
                          GestureDetector(
                            onTap: () => ServerConfigSheet.show(context),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF10B981),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Text(
                                    'Online',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF334155),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // =========================================================
                // 2. KARTU FORM (White Rounded Sheet sesuai Referensi)
                // =========================================================
                Container(
                  transform: Matrix4.translationValues(0, -32, 0),
                  padding: const EdgeInsets.fromLTRB(26, 32, 26, 36),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 28,
                        offset: const Offset(0, -8),
                      ),
                    ],
                  ),
                  child: AnimatedBuilder(
                    animation: _shakeAnimation,
                    builder: (context, child) {
                      return Transform.translate(
                        offset: Offset(_shakeAnimation.value * 0.8, 0),
                        child: child,
                      );
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Judul & Subjudul (Typography tebal & rapi)
                        const Text(
                          'Welcome Back',
                          style: TextStyle(
                            fontSize: 27,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0F172A),
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _validationState == NikValidationState.needActivation
                              ? 'Halo ${_voterFullName ?? "Warga"}, silakan buat kata sandi akun Anda.'
                              : _validationState == NikValidationState.alreadyActive
                                  ? 'Halo ${_voterFullName ?? "Warga"}, masukkan kata sandi untuk memilih.'
                                  : 'Silakan masukkan 16 digit NIK Anda untuk mengakses bilik suara.',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF64748B),
                            height: 1.4,
                          ),
                        ),

                        const SizedBox(height: 22),

                        // Pesan Error Merah (jika ada kesalahan)
                        if (isError) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: const Color(0xFFEF4444), width: 1.2),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 20),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: const TextStyle(
                                      color: Color(0xFF991B1B),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                        ],

                        // ---------------------------------------------------
                        // FIELD 1: INPUT NIK (Pill Shape Halus)
                        // ---------------------------------------------------
                        Container(
                          height: 56,
                          decoration: BoxDecoration(
                            color: (isError && (_validationState == NikValidationState.initial || _validationState == NikValidationState.notRegistered))
                                ? const Color(0xFFFEF2F2)
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: (isError && (_validationState == NikValidationState.initial || _validationState == NikValidationState.notRegistered))
                                  ? const Color(0xFFEF4444)
                                  : Colors.transparent,
                              width: 1.5,
                            ),
                            boxShadow: (isError && (_validationState == NikValidationState.initial || _validationState == NikValidationState.notRegistered))
                                ? [
                                    BoxShadow(
                                      color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Center(
                            child: TextField(
                              controller: _nikController,
                              keyboardType: TextInputType.number,
                              maxLength: 16,
                              onChanged: (_) {
                                if (_errorMessage != null) {
                                  setState(() => _errorMessage = null);
                                }
                              },
                              enabled: _validationState == NikValidationState.initial || _validationState == NikValidationState.notRegistered,
                              style: const TextStyle(
                                color: Color(0xFF0F172A),
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                letterSpacing: 1.0,
                              ),
                              decoration: InputDecoration(
                                hintText: '16 digit NIK KTP',
                                hintStyle: const TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 14,
                                  fontWeight: FontWeight.normal,
                                ),
                                counterText: '',
                                prefixIcon: Padding(
                                  padding: const EdgeInsets.only(left: 18, right: 12),
                                  child: Icon(
                                    Icons.badge_outlined,
                                    color: (isError && (_validationState == NikValidationState.initial || _validationState == NikValidationState.notRegistered))
                                        ? const Color(0xFFDC2626)
                                        : const Color(0xFF64748B),
                                    size: 22,
                                  ),
                                ),
                                prefixIconConstraints: const BoxConstraints(minWidth: 48),
                                suffixIcon: (_validationState == NikValidationState.needActivation || _validationState == NikValidationState.alreadyActive)
                                    ? IconButton(
                                        icon: const Icon(Icons.edit_rounded, color: Color(0xFFDC2626), size: 20),
                                        tooltip: 'Ganti NIK',
                                        onPressed: _resetNikForm,
                                      )
                                    : null,
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              ),
                            ),
                          ),
                        ),

                        // ---------------------------------------------------
                        // KONDISI 1: TAMPILKAN TOMBOL VALIDASI NIK
                        // ---------------------------------------------------
                        if (_validationState == NikValidationState.initial || _validationState == NikValidationState.notRegistered) ...[
                          const SizedBox(height: 16),

                          // Ingat NIK checkbox & Bantuan DPT (seperti referensi)
                          Row(
                            children: [
                              SizedBox(
                                width: 22,
                                height: 22,
                                child: Checkbox(
                                  value: _rememberMe,
                                  activeColor: const Color(0xFFDC2626),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                  onChanged: (val) => setState(() => _rememberMe = val ?? true),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                'Keep me signed in',
                                style: TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const Spacer(),
                              GestureDetector(
                                onTap: () {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Hubungi panitia PPS desa jika NIK Anda belum terdaftar di DPT.'),
                                      backgroundColor: Color(0xFF1E293B),
                                    ),
                                  );
                                },
                                child: const Text(
                                  'Bantuan DPT?',
                                  style: TextStyle(
                                    color: Color(0xFFDC2626),
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 22),

                          // Tombol Utama Merah Marun / Crimson (Pill Button)
                          SizedBox(
                            height: 54,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _validateNik,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFDC2626),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(27)),
                                elevation: 3,
                                shadowColor: const Color(0xFFDC2626).withValues(alpha: 0.4),
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : const Text(
                                      'Periksa Hak Suara',
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                            ),
                          ),
                        ],

                        // ---------------------------------------------------
                        // KONDISI 2: USER BARU BUTUH AKTIVASI (BUAT PASSWORD)
                        // ---------------------------------------------------
                        if (_validationState == NikValidationState.needActivation) ...[
                          const SizedBox(height: 14),

                          // Field Nama Lengkap (harus cocok dengan DPT)
                          Container(
                            height: 56,
                            decoration: BoxDecoration(
                              color: isError ? const Color(0xFFFEF2F2) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                color: isError ? const Color(0xFFEF4444) : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: Center(
                              child: TextField(
                                controller: _fullNameController,
                                textCapitalization: TextCapitalization.words,
                                onChanged: (_) {
                                  if (_errorMessage != null) {
                                    setState(() => _errorMessage = null);
                                  }
                                },
                                style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w600),
                                decoration: const InputDecoration(
                                  hintText: 'Nama Lengkap Sesuai KTP',
                                  hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                                  prefixIcon: Padding(
                                    padding: EdgeInsets.only(left: 18, right: 12),
                                    child: Icon(Icons.person_outline_rounded, color: Color(0xFF64748B), size: 22),
                                  ),
                                  prefixIconConstraints: BoxConstraints(minWidth: 48),
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // Field Password Baru
                          Container(
                            height: 56,
                            decoration: BoxDecoration(
                              color: isError ? const Color(0xFFFEF2F2) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                color: isError ? const Color(0xFFEF4444) : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: Center(
                              child: TextField(
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                onChanged: (_) {
                                  if (_errorMessage != null) {
                                    setState(() => _errorMessage = null);
                                  }
                                },
                                style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w600),
                                decoration: InputDecoration(
                                  hintText: 'Buat Kata Sandi (min. 8 karakter)',
                                  hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                                  prefixIcon: const Padding(
                                    padding: EdgeInsets.only(left: 18, right: 12),
                                    child: Icon(Icons.lock_outline_rounded, color: Color(0xFF64748B), size: 22),
                                  ),
                                  prefixIconConstraints: const BoxConstraints(minWidth: 48),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                      color: const Color(0xFF64748B),
                                      size: 20,
                                    ),
                                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                  ),
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // Field Konfirmasi Password
                          Container(
                            height: 56,
                            decoration: BoxDecoration(
                              color: isError ? const Color(0xFFFEF2F2) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                color: isError ? const Color(0xFFEF4444) : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: Center(
                              child: TextField(
                                controller: _confirmPasswordController,
                                obscureText: _obscurePassword,
                                onChanged: (_) {
                                  if (_errorMessage != null) {
                                    setState(() => _errorMessage = null);
                                  }
                                },
                                style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w600),
                                decoration: const InputDecoration(
                                  hintText: 'Ulangi Kata Sandi',
                                  hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                                  prefixIcon: Padding(
                                    padding: EdgeInsets.only(left: 18, right: 12),
                                    child: Icon(Icons.lock_reset_rounded, color: Color(0xFF64748B), size: 22),
                                  ),
                                  prefixIconConstraints: BoxConstraints(minWidth: 48),
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 22),

                          SizedBox(
                            height: 54,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _activateAndEnrollFace,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFDC2626),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(27)),
                                elevation: 3,
                                shadowColor: const Color(0xFFDC2626).withValues(alpha: 0.4),
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : const Text(
                                      'Aktifkan & Rekam Wajah',
                                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, letterSpacing: 0.3),
                                    ),
                            ),
                          ),
                        ],

                        // ---------------------------------------------------
                        // KONDISI 3: USER LAMA LOGIN
                        // ---------------------------------------------------
                        if (_validationState == NikValidationState.alreadyActive) ...[
                          const SizedBox(height: 14),

                          // Field Password Lama
                          Container(
                            height: 56,
                            decoration: BoxDecoration(
                              color: isError ? const Color(0xFFFEF2F2) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                color: isError ? const Color(0xFFEF4444) : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: Center(
                              child: TextField(
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                onChanged: (_) {
                                  if (_errorMessage != null) {
                                    setState(() => _errorMessage = null);
                                  }
                                },
                                style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w600),
                                decoration: InputDecoration(
                                  hintText: 'Kata Sandi Akun',
                                  hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                                  prefixIcon: const Padding(
                                    padding: EdgeInsets.only(left: 18, right: 12),
                                    child: Icon(Icons.lock_outline_rounded, color: Color(0xFF64748B), size: 22),
                                  ),
                                  prefixIconConstraints: const BoxConstraints(minWidth: 48),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                      color: const Color(0xFF64748B),
                                      size: 20,
                                    ),
                                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                  ),
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              GestureDetector(
                                onTap: () {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Lupa sandi? Silakan temui Panitia Pemilihan Gampong dengan membawa KTP.'),
                                      backgroundColor: Color(0xFF1E293B),
                                    ),
                                  );
                                },
                                child: const Text(
                                  'Forgot Password?',
                                  style: TextStyle(
                                    color: Color(0xFFDC2626),
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 22),

                          SizedBox(
                            height: 54,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _loginExistingUser,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFDC2626),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(27)),
                                elevation: 3,
                                shadowColor: const Color(0xFFDC2626).withValues(alpha: 0.4),
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : const Text(
                                      'Log In ke Bilik Suara',
                                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, letterSpacing: 0.3),
                                    ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 26),

                        // ---------------------------------------------------
                        // PEMISAH: "Or Continue With" (Gaya Referensi)
                        // ---------------------------------------------------
                        Row(
                          children: [
                            const Expanded(child: Divider(color: Color(0xFFE2E8F0), thickness: 1)),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              child: Text(
                                'Or Continue With',
                                style: TextStyle(
                                  color: Colors.grey.shade500,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const Expanded(child: Divider(color: Color(0xFFE2E8F0), thickness: 1)),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // Tombol Opsi Alternatif (Pindai Wajah & Cek DPT)
                        Row(
                          children: [
                            // Opsi 1: Pindai Wajah
                            Expanded(
                              child: Container(
                                height: 50,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(25),
                                  border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.03),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(25),
                                  onTap: () async {
                                    final messenger = ScaffoldMessenger.of(context);
                                    final nik = _nikController.text.trim();
                                    if (nik.length != 16 || !RegExp(r'^\d+$').hasMatch(nik)) {
                                      _triggerErrorShake('Masukkan 16 digit NIK terlebih dahulu untuk cek status Face ID.');
                                      return;
                                    }
                                    if (_validationState == NikValidationState.initial ||
                                        _validationState == NikValidationState.notRegistered) {
                                      await _validateNik();
                                      if (!mounted) return;
                                    }
                                    final infoMsg = _validationState == NikValidationState.needActivation
                                        ? 'Akun belum aktif. Buat sandi terlebih dahulu, lalu lanjut rekam wajah.'
                                        : _validationState == NikValidationState.alreadyActive
                                            ? 'Masukkan kata sandi akun untuk masuk; verifikasi wajah dilakukan sebelum mencoblos.'
                                            : 'NIK tidak ditemukan di DPT.';
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text(infoMsg),
                                        backgroundColor: const Color(0xFF1E293B),
                                      ),
                                    );
                                  },
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: const [
                                      Icon(Icons.face_retouching_natural_rounded, color: Color(0xFFDC2626), size: 20),
                                      SizedBox(width: 8),
                                      Text(
                                        'Face ID',
                                        style: TextStyle(
                                          color: Color(0xFF1E293B),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),

                            // Opsi 2: Cek DPT Desa
                            Expanded(
                              child: Container(
                                height: 50,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(25),
                                  border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.03),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(25),
                                  onTap: () {
                                    final nik = _nikController.text.trim();
                                    if (nik.length == 16 && RegExp(r'^\d+$').hasMatch(nik)) {
                                      _validateNik();
                                    } else {
                                      _triggerErrorShake('Masukkan 16 digit NIK terlebih dahulu untuk mengecek DPT.');
                                    }
                                  },
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: const [
                                      Icon(Icons.how_to_reg_rounded, color: Color(0xFF2563EB), size: 20),
                                      SizedBox(width: 8),
                                      Text(
                                        'Cek DPT',
                                        style: TextStyle(
                                          color: Color(0xFF1E293B),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 24),

                        // Link Hubungi Panitia (Don't have account? Sign Up)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              "Don't have any account? ",
                              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                            ),
                            GestureDetector(
                              onTap: () {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Pendaftaran DPT dilayani di Kantor Keuchik / Balai Desa.'),
                                    backgroundColor: Color(0xFF1E293B),
                                  ),
                                );
                              },
                              child: const Text(
                                'Hubungi PPS',
                                style: TextStyle(
                                  color: Color(0xFF0F172A),
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 18),

                        // Quick Action Link (Pantau Hasil Hitung Cepat Publik)
                        Center(
                          child: GestureDetector(
                            onTap: () {
                              AppLoading.navigateTo(
                                context,
                                const QuickCountScreen(),
                                message: 'Memuat Hitung Cepat...',
                              );
                            },
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Text(
                                  'Pantau Hasil Hitung Cepat',
                                  style: TextStyle(
                                    color: Color(0xFFDC2626),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                  ),
                                ),
                                SizedBox(width: 4),
                                Icon(Icons.arrow_forward_rounded, size: 16, color: Color(0xFFDC2626)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

