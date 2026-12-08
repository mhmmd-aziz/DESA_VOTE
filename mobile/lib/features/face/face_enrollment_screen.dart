import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/ballot_loader.dart';
import '../../core/liveness_capture.dart';
import '../dashboard/dashboard_screen.dart';

class FaceEnrollmentScreen extends StatefulWidget {
  final String voterName;
  final String nik;

  const FaceEnrollmentScreen({
    super.key,
    required this.voterName,
    required this.nik,
  });

  @override
  State<FaceEnrollmentScreen> createState() => _FaceEnrollmentScreenState();
}

class _FaceEnrollmentScreenState extends State<FaceEnrollmentScreen> {
  bool _isLoading = false;
  String? _errorMessage;
  String? _selectedImageBase64;
  List<String>? _livenessFrames;
  String? _challengeToken;
  bool _isSuccess = false;

  Future<void> _pickPhoto({bool fromCamera = true}) async {
    setState(() {
      _errorMessage = null;
    });
    final capture = await captureBiometricLiveness(context);
    if (!mounted) return;

    if (capture.error != null) {
      setState(() {
        _errorMessage = capture.error;
      });
      return;
    }

    if (capture.result != null) {
      setState(() {
        _livenessFrames = capture.result!.frames;
        _challengeToken = capture.result!.challengeToken;
        _selectedImageBase64 = capture.result!.previewBase64;
        _errorMessage = null;
      });
    }
  }

  Future<void> _submitFaceBiometric() async {
    if (_selectedImageBase64 == null ||
        _selectedImageBase64!.isEmpty ||
        _livenessFrames == null ||
        _livenessFrames!.length < 2 ||
        _challengeToken == null) {
      setState(() {
        _errorMessage = 'Silakan jalankan uji keaktifan kamera terlebih dahulu. '
            'Perekaman wajib dilakukan langsung dari kamera (bukan foto statis atau layar HP).';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    AppLoading.show(context, message: 'Memverifikasi Keaktifan & Biometrik Wajah...');
    final res = await ApiService.enrollFace(
      _selectedImageBase64!,
      livenessFrames: _livenessFrames,
      challengeToken: _challengeToken,
    );
    AppLoading.hide();

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });

    if (res['success'] == true) {
      setState(() {
        _isSuccess = true;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Biometrik wajah berhasil didaftarkan!'),
          backgroundColor: Color(0xFF10B981),
        ),
      );

      await Future.delayed(const Duration(milliseconds: 600));
      if (!mounted) return;

      AppLoading.navigateTo(
        context,
        const DashboardScreen(),
        message: 'Menyimpan & Membuka Beranda...',
        replace: true,
      );
    } else {
      setState(() {
        // Challenge token bersifat sekali pakai, jadi reset rangkaian agar user memindai ulang jika ditolak.
        _livenessFrames = null;
        _challengeToken = null;
        _selectedImageBase64 = null;
        _errorMessage = res['message'] ?? 'Gagal memproses uji keaktifan wajah. Ikuti panduan gerakan di kamera.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Perekaman Wajah (Biometrik)',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Color(0xFF111827)),
        ),
        actions: [
          TextButton(
            onPressed: () {
              AppLoading.navigateTo(
                context,
                const DashboardScreen(),
                message: 'Membuka Beranda...',
                replace: true,
              );
            },
            child: const Text('Nanti', style: TextStyle(color: Color(0xFF6B7280))),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Identitas Pemilih
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFDC2626).withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.person_rounded, color: Color(0xFFDC2626)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.voterName,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF111827)),
                          ),
                          Text(
                            'NIK: ${widget.nik}',
                            style: const TextStyle(color: Color(0xFF6B7280), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // Pesan error jika ada
              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFDC2626)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: Color(0xFF991B1B), fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Frame / Oval Viewfinder Wajah
              Center(
                child: GestureDetector(
                  onTap: () => _pickPhoto(fromCamera: true),
                  child: Container(
                    width: 250,
                    height: 300,
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Preview jika foto terpilih
                        if (_selectedImageBase64 != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: Image.memory(
                              base64Decode(_selectedImageBase64!),
                              width: 250,
                              height: 300,
                              fit: BoxFit.cover,
                            ),
                          )
                        else
                          // Face guide placeholder
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 130,
                                height: 160,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(65),
                                  border: Border.all(
                                    color: _isSuccess ? const Color(0xFF10B981) : Colors.white38,
                                    width: 2.5,
                                  ),
                                ),
                                child: Center(
                                  child: Icon(
                                    _isSuccess ? Icons.check_circle_rounded : Icons.face_rounded,
                                    size: 70,
                                    color: _isSuccess ? const Color(0xFF10B981) : Colors.white54,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _isSuccess ? 'Wajah Terdaftar!' : 'Ketuk untuk Buka Kamera / Foto',
                                style: TextStyle(
                                  color: _isSuccess ? const Color(0xFF10B981) : Colors.white70,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),

                        // Corner markers
                        Positioned(
                          top: 14,
                          left: 14,
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: const BoxDecoration(
                              border: Border(
                                top: BorderSide(color: Color(0xFFDC2626), width: 3),
                                left: BorderSide(color: Color(0xFFDC2626), width: 3),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 14,
                          right: 14,
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: const BoxDecoration(
                              border: Border(
                                top: BorderSide(color: Color(0xFFDC2626), width: 3),
                                right: BorderSide(color: Color(0xFFDC2626), width: 3),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 14,
                          left: 14,
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(color: Color(0xFFDC2626), width: 3),
                                left: BorderSide(color: Color(0xFFDC2626), width: 3),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 14,
                          right: 14,
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(color: Color(0xFFDC2626), width: 3),
                                right: BorderSide(color: Color(0xFFDC2626), width: 3),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Tombol Uji Keaktifan Kamera langsung (unggah foto statis dinonaktifkan demi keamanan)
              ElevatedButton.icon(
                onPressed: () => _pickPhoto(fromCamera: true),
                icon: const Icon(Icons.camera_alt_rounded, size: 20),
                label: Text(
                  _selectedImageBase64 != null ? 'Ulangi Scan Keaktifan Kamera' : 'Mulai Scan Wajah (Anti-Foto HP)',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),

              const SizedBox(height: 14),

              // Tombol Konfirmasi Perekaman Wajah
              ElevatedButton(
                onPressed: _isLoading ? null : _submitFaceBiometric,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _selectedImageBase64 != null ? const Color(0xFF0F172A) : const Color(0xFF475569),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _isLoading
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.verified_rounded, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            _selectedImageBase64 != null ? 'VERIFIKASI & DAFTARKAN WAJAH' : 'AMBIL FOTO WAJAH DULU',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 0.5),
                          ),
                        ],
                      ),
              ),

              const SizedBox(height: 14),

              Center(
                child: TextButton(
                  onPressed: () {
                    AppLoading.navigateTo(
                      context,
                      const DashboardScreen(),
                      message: 'Membuka Beranda...',
                      replace: true,
                    );
                  },
                  child: const Text('Lewati & Masuk Dashboard', style: TextStyle(color: Color(0xFF6B7280), fontSize: 13)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
