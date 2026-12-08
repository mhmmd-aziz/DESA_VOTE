import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../core/api_service.dart';
import '../face/face_enrollment_screen.dart';
import 'login_screen.dart';

class ActivationScreen extends StatefulWidget {
  const ActivationScreen({super.key});

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  final _nikController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  int _currentStep = 1; // 1: Cek NIK, 2: Buat Password
  bool _isLoading = false;
  String? _errorMessage;
  String? _voterFullName;
  bool _obscurePassword = true;

  // Langkah 1: Periksa NIK di DPT
  Future<void> _checkNik() async {
    final nik = _nikController.text.trim();
    if (nik.length != 16 || !RegExp(r'^\d+$').hasMatch(nik)) {
      setState(() {
        _errorMessage = 'NIK harus terdiri dari 16 digit angka sesuai KTP.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final res = await ApiService.checkNik(nik);

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });

    if (res['success'] == true) {
      final data = res['data'];
      if (data['is_account_active'] == true) {
        setState(() {
          _errorMessage = 'Akun untuk NIK ini sudah aktif. Silakan langsung masuk di menu Login.';
        });
      } else {
        setState(() {
          _voterFullName = data['full_name'];
          _currentStep = 2; // Lanjut ke step pembuatan password
        });
      }
    } else {
      setState(() {
        _errorMessage = res['message'] ?? 'NIK tidak ditemukan dalam DPT Gampong.';
      });
    }
  }

  // Langkah 2: Buat Password & Aktifkan Akun
  Future<void> _activateAccount() async {
    final fullName = _fullNameController.text.trim();
    final password = _passwordController.text;
    final confirm = _confirmPasswordController.text;

    if (fullName.length < 3) {
      setState(() {
        _errorMessage = 'Masukkan nama lengkap sesuai KTP (minimal 3 karakter).';
      });
      return;
    }

    if (password.length < 8) {
      setState(() {
        _errorMessage = 'Kata sandi minimal 8 karakter demi keamanan akun Anda.';
      });
      return;
    }

    if (password != confirm) {
      setState(() {
        _errorMessage = 'Konfirmasi kata sandi tidak cocok.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final res = await ApiService.activateAccount(
      nik: _nikController.text.trim(),
      fullName: fullName,
      password: password,
    );

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });

    if (res['success'] == true) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Akun berhasil diaktifkan! Silakan lanjutkan dengan mendaftarkan biometrik wajah Anda.'),
          backgroundColor: AppTheme.accentSuccess,
        ),
      );

      // Arahkan ke perekaman wajah
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => FaceEnrollmentScreen(
            voterName: fullName,
            nik: _nikController.text.trim(),
          ),
        ),
      );
    } else {
      setState(() {
        _errorMessage = res['message'] ?? 'Gagal mengaktifkan akun.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text(
          'Aktivasi Akun DPT',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const LoginScreen()),
            );
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Indikator Step
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: Row(
                  children: [
                    _buildStepIndicator(
                      stepNumber: 1,
                      title: 'Cek DPT',
                      isActive: _currentStep == 1,
                      isCompleted: _currentStep > 1,
                    ),
                    Expanded(
                      child: Container(
                        height: 2,
                        color: _currentStep > 1 ? AppTheme.primaryColor : const Color(0xFFE5E7EB),
                      ),
                    ),
                    _buildStepIndicator(
                      stepNumber: 2,
                      title: 'Kata Sandi',
                      isActive: _currentStep == 2,
                      isCompleted: false,
                    ),
                    Expanded(
                      child: Container(
                        height: 2,
                        color: const Color(0xFFE5E7EB),
                      ),
                    ),
                    _buildStepIndicator(
                      stepNumber: 3,
                      title: 'Scan Wajah',
                      isActive: false,
                      isCompleted: false,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Pesan Error jika ada
              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFDC2626)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: Color(0xFF991B1B), fontSize: 13, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // STEP 1: FORM CEK NIK
              if (_currentStep == 1) ...[
                const Text(
                  'Verifikasi NIK Anda',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF111827),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Masukkan 16 digit NIK sesuai KTP. Sistem akan mencocokkan data Anda dengan Daftar Pemilih Tetap (DPT) yang telah disahkan Panitia Gampong.',
                  style: TextStyle(color: Color(0xFF6B7280), fontSize: 13, height: 1.5),
                ),
                const SizedBox(height: 28),

                TextField(
                  controller: _nikController,
                  keyboardType: TextInputType.number,
                  maxLength: 16,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1.5),
                  decoration: InputDecoration(
                    labelText: 'Nomor Induk Kependudukan (NIK)',
                    hintText: 'Contoh: 1101011504980001',
                    prefixIcon: const Icon(Icons.badge_rounded, color: AppTheme.primaryColor),
                    counterText: '${_nikController.text.length}/16 digit',
                  ),
                  onChanged: (val) {
                    setState(() {});
                  },
                ),

                const SizedBox(height: 24),

                ElevatedButton(
                  onPressed: _isLoading ? null : _checkNik,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'PERIKSA NIK DI DPT',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, letterSpacing: 0.8),
                            ),
                            SizedBox(width: 8),
                            Icon(Icons.arrow_forward_rounded, size: 18),
                          ],
                        ),
                ),
              ],

              // STEP 2: FORM BUAT PASSWORD
              if (_currentStep == 2) ...[
                // Banner Sukses NIK Terdaftar
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF10B981)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.check_rounded, color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'NIK Terdaftar di DPT Gampong ✓',
                              style: TextStyle(
                                color: Color(0xFF065F46),
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _voterFullName ?? '',
                              style: const TextStyle(
                                color: Color(0xFF111827),
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              'NIK: ${_nikController.text}',
                              style: const TextStyle(color: Color(0xFF047857), fontSize: 12),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Nama disamarkan untuk keamanan. Ketik nama lengkap Anda di bawah.',
                              style: TextStyle(color: Color(0xFF065F46), fontSize: 11, height: 1.3),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                const Text(
                  'Buat Kata Sandi Akun',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF111827),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Buat kata sandi rahasia untuk akun Anda. Kata sandi ini akan digunakan saat login ke aplikasi.',
                  style: TextStyle(color: Color(0xFF6B7280), fontSize: 13, height: 1.4),
                ),

                const SizedBox(height: 20),

                // Nama lengkap (wajib cocok dengan DPT) - dicek ulang oleh backend.
                TextField(
                  controller: _fullNameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nama Lengkap Sesuai KTP',
                    hintText: 'Ketik nama lengkap Anda',
                    prefixIcon: Icon(Icons.person_outline_rounded, color: AppTheme.primaryColor),
                  ),
                ),

                const SizedBox(height: 16),

                // Password field
                TextField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'Kata Sandi Baru',
                    hintText: 'Minimal 8 karakter',
                    prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppTheme.primaryColor),
                    suffixIcon: IconButton(
                      icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Confirm Password field
                TextField(
                  controller: _confirmPasswordController,
                  obscureText: _obscurePassword,
                  decoration: const InputDecoration(
                    labelText: 'Konfirmasi Kata Sandi',
                    hintText: 'Ulangi kata sandi di atas',
                    prefixIcon: Icon(Icons.lock_reset_rounded, color: AppTheme.primaryColor),
                  ),
                ),

                const SizedBox(height: 28),

                ElevatedButton(
                  onPressed: _isLoading ? null : _activateAccount,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'AKTIFKAN & LANJUT REKAM WAJAH',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 0.5),
                            ),
                            SizedBox(width: 8),
                            Icon(Icons.arrow_forward_rounded, size: 18),
                          ],
                        ),
                ),

                const SizedBox(height: 12),

                TextButton(
                  onPressed: () {
                    setState(() {
                      _currentStep = 1;
                    });
                  },
                  child: const Text('Ganti NIK Lain', style: TextStyle(color: Color(0xFF6B7280))),
                ),
              ],

              const SizedBox(height: 28),

              // Bantuan
              Center(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('Sudah punya akun?', style: TextStyle(color: Color(0xFF6B7280))),
                    TextButton(
                      onPressed: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(builder: (context) => const LoginScreen()),
                        );
                      },
                      child: const Text(
                        'Masuk di Sini',
                        style: TextStyle(color: AppTheme.primaryColor, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepIndicator({
    required int stepNumber,
    required String title,
    required bool isActive,
    required bool isCompleted,
  }) {
    Color bg = const Color(0xFFF3F4F6);
    Color fg = const Color(0xFF9CA3AF);

    if (isCompleted) {
      bg = const Color(0xFF10B981);
      fg = Colors.white;
    } else if (isActive) {
      bg = AppTheme.primaryColor;
      fg = Colors.white;
    }

    return Column(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: isCompleted
                ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
                : Text(
                    '$stepNumber',
                    style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          title,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isActive || isCompleted ? FontWeight.bold : FontWeight.normal,
            color: isActive ? AppTheme.primaryColor : const Color(0xFF6B7280),
          ),
        ),
      ],
    );
  }
}
