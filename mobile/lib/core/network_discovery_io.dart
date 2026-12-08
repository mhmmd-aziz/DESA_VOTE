import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class NetworkDiscovery {
  /// Test whether a given IP/host is actively running the Geuchik Election FastAPI backend
  static Future<bool> testBackend(
    String host, {
    int port = 8000,
    Duration timeout = const Duration(milliseconds: 700),
  }) async {
    try {
      final uri = Uri.parse('http://$host:$port/');
      final res = await http.get(uri).timeout(timeout);
      if (res.statusCode == 200) {
        // FastAPI root returns {"message": "Selamat datang di API Geuchik Election System"}
        if (res.body.contains('Geuchik') || res.body.contains('API') || res.body.contains('message')) {
          return true;
        }
      }
    } catch (_) {
      // Failed connection or timed out
    }
    return false;
  }

  /// Get all local IPv4 non-loopback addresses of the phone
  static Future<List<String>> getLocalIpv4Addresses() async {
    final ips = <String>[];
    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      for (final interface in interfaces) {
        for (final addr in interface.addresses) {
          if (!addr.isLoopback && addr.type == InternetAddressType.IPv4) {
            ips.add(addr.address);
          }
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('[NetworkDiscovery] Gagal membaca network interfaces: $e');
      }
    }
    return ips;
  }

  /// Automatically discover the backend server IP.
  /// Priority:
  /// 1. 127.0.0.1 (USB with ADB reverse)
  /// 2. 10.0.2.2 (Android Emulator)
  /// 3. Subnet scan on Wi-Fi (e.g. 192.168.x.x)
  static Future<String?> discoverServerIp({
    int port = 8000,
    Function(String status)? onProgress,
  }) async {
    // 1. Cek USB reverse port forwarding (127.0.0.1)
    onProgress?.call('Memeriksa koneksi USB (127.0.0.1)...');
    if (await testBackend('127.0.0.1', port: port, timeout: const Duration(milliseconds: 500))) {
      if (kDebugMode) print('[NetworkDiscovery] Server ditemukan via USB (127.0.0.1:$port)');
      return '127.0.0.1';
    }

    // 2. Cek Android Emulator loopback (10.0.2.2)
    onProgress?.call('Memeriksa Android Emulator (10.0.2.2)...');
    if (await testBackend('10.0.2.2', port: port, timeout: const Duration(milliseconds: 500))) {
      if (kDebugMode) print('[NetworkDiscovery] Server ditemukan via Emulator (10.0.2.2:$port)');
      return '10.0.2.2';
    }

    // 3. Pindai subnet Wi-Fi lokal
    final localIps = await getLocalIpv4Addresses();
    if (localIps.isEmpty) {
      if (kDebugMode) print('[NetworkDiscovery] Tidak ada antarmuka jaringan IPv4 aktif.');
      return null;
    }

    for (final myIp in localIps) {
      final parts = myIp.split('.');
      if (parts.length != 4) continue;
      final subnet = '${parts[0]}.${parts[1]}.${parts[2]}';
      final myLastOctet = int.tryParse(parts[3]) ?? 100;

      onProgress?.call('Memindai jaringan Wi-Fi ($subnet.*)...');
      if (kDebugMode) print('[NetworkDiscovery] Memindai subnet $subnet.*...');

      // Susun urutan kandidat berdasarkan kemungkinan paling besar
      final Set<int> candidateOctets = {};
      
      // Biasanya host / gateway / hotspot adalah .1
      candidateOctets.add(1);

      // Tetangga terdekat di sekitar IP HP (+- 10)
      for (int offset = 1; offset <= 10; offset++) {
        if (myLastOctet - offset >= 1) candidateOctets.add(myLastOctet - offset);
        if (myLastOctet + offset <= 254) candidateOctets.add(myLastOctet + offset);
      }

      // Sisa seluruh IP dari 2 sampai 254
      for (int i = 2; i <= 254; i++) {
        candidateOctets.add(i);
      }

      final candidateList = candidateOctets.toList();
      final completer = Completer<String?>();
      const batchSize = 30; // 30 socket paralel secara bersamaan

      for (int i = 0; i < candidateList.length; i += batchSize) {
        if (completer.isCompleted) break;
        final end = (i + batchSize > candidateList.length) ? candidateList.length : i + batchSize;
        final batch = candidateList.sublist(i, end);

        await Future.wait(batch.map((octet) async {
          if (completer.isCompleted) return;
          final targetIp = '$subnet.$octet';

          try {
            // TCP connect test cepat (300ms)
            final socket = await Socket.connect(
              targetIp,
              port,
              timeout: const Duration(milliseconds: 300),
            );
            socket.destroy();

            // Port 8000 terbuka! Validasi apakah responsnya adalah backend Geuchik
            if (await testBackend(targetIp, port: port, timeout: const Duration(milliseconds: 700))) {
              if (!completer.isCompleted) {
                if (kDebugMode) print('[NetworkDiscovery] Ditemukan server di $targetIp:$port!');
                completer.complete(targetIp);
              }
            }
          } catch (_) {
            // Abaikan kegagalan socket
          }
        }));

        if (completer.isCompleted) break;
      }

      if (completer.isCompleted) {
        return await completer.future;
      }
    }

    return null;
  }
}
