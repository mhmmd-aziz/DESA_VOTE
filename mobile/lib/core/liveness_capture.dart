import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'api_service.dart';
import 'photo_picker.dart';

class LivenessCaptureResult {
  final List<String> frames;
  final String challengeToken;
  final String instruction;
  final String previewBase64;

  const LivenessCaptureResult({
    required this.frames,
    required this.challengeToken,
    required this.instruction,
    required this.previewBase64,
  });
}

String _stripDataUrlPrefix(String raw) {
  final comma = raw.indexOf(',');
  return comma >= 0 ? raw.substring(comma + 1) : raw;
}

/// Mengambil tantangan liveness acak dari backend lalu memandu perekaman multi-frame
/// (menolak foto statis atau foto yang ditempel dari layar HP).
Future<({LivenessCaptureResult? result, String? error, int? statusCode})> captureBiometricLiveness(
  BuildContext context,
) async {
  final challengeRes = await ApiService.getLivenessChallenge();
  if (challengeRes['success'] != true || challengeRes['data'] is! Map) {
    return (
      result: null,
      error: challengeRes['message']?.toString() ?? 'Gagal memulai sesi uji keaktifan kamera.',
      statusCode: challengeRes['statusCode'] as int?,
    );
  }

  final challengeData = challengeRes['data'] as Map;
  final String challengeToken = challengeData['challenge_token']?.toString() ?? '';
  final String challengeType = challengeData['challenge_type']?.toString() ?? 'turn_head';
  final String instruction = challengeData['instruction']?.toString() ??
      'Hadap LURUS lalu palingkan kepala perlahan ke kiri atau kanan.';

  if (challengeToken.isEmpty) {
    return (
      result: null,
      error: 'Token tantangan kamera tidak diterima dari server.',
      statusCode: null,
    );
  }

  if (!context.mounted) {
    return (result: null, error: null, statusCode: null);
  }

  try {
    List<String>? rawFrames;
    if (kIsWeb) {
      rawFrames = await captureLivenessFrames(
        instruction: instruction,
        challengeType: challengeType,
      );
    } else {
      // Pada perangkat mobile native tanpa modul streaming, minta 2 pose berurutan via kamera depan.
      final first = await pickImageBase64(fromCamera: true, allowGalleryFallback: false);
      if (first == null || first.isEmpty) {
        return (result: null, error: null, statusCode: null);
      }
      if (!context.mounted) return (result: null, error: null, statusCode: null);
      final bool? proceedSecond = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('Langkah 2/2: Uji Keaktifan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          content: Text(
            'Pose ke-1 tersimpan.\n\nSekarang ambil pose ke-2 dengan gerakan berikut:\n$instruction',
            style: const TextStyle(fontSize: 13.5, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.camera_alt_rounded, size: 17),
              label: const Text('Ambil Pose Ke-2'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
      if (proceedSecond != true) {
        return (result: null, error: null, statusCode: null);
      }
      final second = await pickImageBase64(fromCamera: true, allowGalleryFallback: false);
      if (second == null || second.isEmpty) {
        return (result: null, error: null, statusCode: null);
      }
      rawFrames = [first, second];
    }

    if (rawFrames == null || rawFrames.isEmpty) {
      return (result: null, error: null, statusCode: null);
    }

    return (
      result: LivenessCaptureResult(
        frames: rawFrames,
        challengeToken: challengeToken,
        instruction: instruction,
        previewBase64: _stripDataUrlPrefix(rawFrames.first),
      ),
      error: null,
      statusCode: null,
    );
  } catch (e) {
    return (
      result: null,
      error: e.toString().replaceFirst('Exception: ', ''),
      statusCode: null,
    );
  }
}
