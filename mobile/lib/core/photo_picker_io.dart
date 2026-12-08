import 'dart:convert';
import 'package:image_picker/image_picker.dart';

/// Membuka kamera depan HP fisik (atau galeri jika diizinkan) untuk mengambil foto selfie pemilih.
Future<String?> pickImageBase64({
  bool fromCamera = true,
  bool allowGalleryFallback = false,
}) async {
  final picker = ImagePicker();
  try {
    final XFile? photo = await picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (photo != null) {
      final bytes = await photo.readAsBytes();
      return base64Encode(bytes);
    }
    return null;
  } catch (e) {
    if (fromCamera && allowGalleryFallback) {
      try {
        final XFile? galleryPhoto = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 800,
          maxHeight: 800,
          imageQuality: 85,
        );
        if (galleryPhoto != null) {
          final bytes = await galleryPhoto.readAsBytes();
          return base64Encode(bytes);
        }
        return null;
      } catch (_) {}
    }
    rethrow;
  }
}

/// Menangkap 2 pose kamera berurutan pada perangkat native untuk fallback uji liveness.
Future<List<String>?> captureLivenessFrames({
  required String instruction,
  required String challengeType,
}) async {
  final first = await pickImageBase64(fromCamera: true, allowGalleryFallback: false);
  if (first == null || first.isEmpty) return null;
  final second = await pickImageBase64(fromCamera: true, allowGalleryFallback: false);
  if (second == null || second.isEmpty) return null;
  return [first, second];
}
