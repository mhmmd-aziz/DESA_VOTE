import 'package:flutter/material.dart';
import 'api_service.dart';

class ServerConfigSheet extends StatefulWidget {
  const ServerConfigSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const ServerConfigSheet(),
    );
  }

  @override
  State<ServerConfigSheet> createState() => _ServerConfigSheetState();
}

class _ServerConfigSheetState extends State<ServerConfigSheet> {
  final _hostController = TextEditingController();
  bool _isScanning = false;
  bool _isTesting = false;
  String _scanStatus = '';
  String? _statusMessage;
  bool _isSuccess = false;

  @override
  void initState() {
    super.initState();
    _hostController.text = ApiService.serverHost;
    _checkCurrentConnection();
  }

  @override
  void dispose() {
    _hostController.dispose();
    super.dispose();
  }

  Future<void> _checkCurrentConnection() async {
    setState(() {
      _isTesting = true;
      _statusMessage = null;
    });

    final ok = await ApiService.testConnection();

    if (mounted) {
      setState(() {
        _isTesting = false;
        _isSuccess = ok;
        _statusMessage = ok
            ? 'Terhubung dengan backend Geuchik Election! (Status: Aktif)'
            : 'Belum terhubung ke backend. Silakan gunakan USB atau Scan Wi-Fi.';
      });
    }
  }

  Future<void> _switchToUsb() async {
    setState(() {
      _isTesting = true;
      _statusMessage = 'Menghubungkan ke USB (127.0.0.1:8000)...';
    });

    final ok = await ApiService.setCustomServer('127.0.0.1', port: 8000);
    _hostController.text = '127.0.0.1';

    if (mounted) {
      setState(() {
        _isTesting = false;
        _isSuccess = ok;
        _statusMessage = ok
            ? 'Berhasil terhubung via USB (127.0.0.1:8000)!'
            : 'Koneksi 127.0.0.1 gagal. Pastikan kabel USB terpasang dan jalankan setup_usb.bat di PC.';
      });
    }
  }

  Future<void> _autoScanWifi() async {
    setState(() {
      _isScanning = true;
      _scanStatus = 'Mencari server di jaringan Wi-Fi...';
      _statusMessage = null;
    });

    final ok = await ApiService.autoDiscoverServer(
      onProgress: (status) {
        if (mounted) {
          setState(() {
            _scanStatus = status;
          });
        }
      },
    );

    if (mounted) {
      _hostController.text = ApiService.serverHost;
      setState(() {
        _isScanning = false;
        _isSuccess = ok;
        _statusMessage = ok
            ? 'Server ditemukan di: ${ApiService.serverHost}:8000'
            : 'Server tidak ditemukan di Wi-Fi. Pastikan PC & HP di Wi-Fi yang sama, atau gunakan kabel USB.';
      });
    }
  }

  Future<void> _saveManual() async {
    final host = _hostController.text.trim();
    if (host.isEmpty) return;

    setState(() {
      _isTesting = true;
      _statusMessage = 'Menguji koneksi ke $host...';
    });

    final ok = await ApiService.setCustomServer(host, port: 8000);

    if (mounted) {
      setState(() {
        _isTesting = false;
        _isSuccess = ok;
        _statusMessage = ok
            ? 'Berhasil terhubung ke $host:8000!'
            : 'Gagal menghubungi $host:8000. Periksa kembali IP komputer Anda.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(24, 20, 24, 20 + bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Garis handle modal
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.settings_ethernet_rounded, color: Color(0xFFDC2626), size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pengaturan IP Server',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF111827)),
                    ),
                    Text(
                      'Otomatis menyesuaikan saat ganti Wi-Fi / USB',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.grey),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Status Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: _isSuccess ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _isSuccess ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _isSuccess ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                  color: _isSuccess ? const Color(0xFF10B981) : const Color(0xFFD97706),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'URL Aktif: ${ApiService.baseUrl}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _isSuccess ? const Color(0xFF065F46) : const Color(0xFF92400E),
                        ),
                      ),
                      if (_statusMessage != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          _statusMessage!,
                          style: TextStyle(
                            fontSize: 11,
                            color: _isSuccess ? const Color(0xFF047857) : const Color(0xFFB45309),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_isTesting || _isScanning)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFDC2626)),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Tombol Pilihan Cepat: 1. Mode USB (Kabel)
          ElevatedButton.icon(
            onPressed: (_isScanning || _isTesting) ? null : _switchToUsb,
            icon: const Icon(Icons.usb_rounded, size: 20),
            label: const Text('Gunakan Mode USB (127.0.0.1) - Paling Stabil'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF111827),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              elevation: 0,
            ),
          ),

          const SizedBox(height: 10),

          // Tombol Pilihan Cepat: 2. Pindai Wi-Fi Otomatis
          OutlinedButton.icon(
            onPressed: (_isScanning || _isTesting) ? null : _autoScanWifi,
            icon: _isScanning
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFDC2626)),
                  )
                : const Icon(Icons.radar_rounded, color: Color(0xFFDC2626), size: 20),
            label: Text(
              _isScanning ? _scanStatus : 'Pindai Wi-Fi Otomatis (Cari Server PC)',
              style: const TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: const BorderSide(color: Color(0xFFDC2626)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),

          const SizedBox(height: 18),

          // Input Manual
          const Text(
            'Atau masukkan IP Komputer secara manual:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF4B5563)),
          ),
          const SizedBox(height: 8),

          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _hostController,
                  keyboardType: TextInputType.text,
                  decoration: InputDecoration(
                    hintText: 'Contoh: 192.168.1.15',
                    prefixIcon: const Icon(Icons.computer_rounded, size: 20, color: Colors.grey),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: (_isScanning || _isTesting) ? null : _saveManual,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: const Text('Simpan'),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Tips USB
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lightbulb_outline_rounded, color: Color(0xFFDC2626), size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tips USB: Jika pakai kabel USB, koneksi tidak akan pernah putus meski Anda ganti Wi-Fi berkali-kali! Cukup jalankan script setup_usb.bat di folder proyek jika kabel sempat dicabut.',
                    style: TextStyle(fontSize: 11, color: Color(0xFF4B5563), height: 1.3),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
