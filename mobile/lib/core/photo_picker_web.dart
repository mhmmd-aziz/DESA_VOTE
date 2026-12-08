// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:async';
import 'dart:html' as html;
import 'dart:math' as math;

/// Mengambil 1 frame JPEG terkompresi dari elemen `<video>` WebRTC.
String _grabVideoFrameDataUrl(html.VideoElement video) {
  final vw = video.videoWidth;
  final vh = video.videoHeight;
  const maxDim = 800.0;
  final scale = math.min(1.0, maxDim / math.max(vw, vh));
  final targetW = math.max(1, (vw * scale).round());
  final targetH = math.max(1, (vh * scale).round());

  final canvas = html.CanvasElement(width: targetW, height: targetH);
  final ctx = canvas.context2D;
  ctx.drawImageScaled(video, 0, 0, targetW, targetH);
  return canvas.toDataUrl('image/jpeg', 0.85);
}

Future<html.MediaStream> _openFrontCameraStream({bool allowGalleryFallback = false}) async {
  final mediaDevices = html.window.navigator.mediaDevices;
  if (mediaDevices == null) {
    throw Exception(
      'Akses kamera langsung browser tidak tersedia. Buka lewat http://localhost:8080 atau HTTPS agar anti-foto/layar aktif.',
    );
  }

  try {
    return await mediaDevices.getUserMedia({
      'video': {
        'facingMode': 'user',
        'width': {'ideal': 720},
        'height': {'ideal': 960},
      },
      'audio': false,
    });
  } catch (err) {
    final msg = err.toString().toLowerCase();
    if (msg.contains('notallowed') || msg.contains('permission')) {
      throw Exception(
        'Izin kamera ditolak browser. Klik ikon pengaturan di bilah alamat Chrome untuk mengizinkan kamera.',
      );
    }
    throw Exception(
      'Tidak dapat membuka kamera Chrome ($err). Pastikan webcam tidak sedang dipakai aplikasi lain.',
    );
  }
}

/// Mengambil foto wajah dari kamera browser (WebRTC getUserMedia) atau file picker (Unggah).
Future<String?> pickImageBase64({
  bool fromCamera = true,
  bool allowGalleryFallback = false,
}) async {
  if (!fromCamera) {
    return _pickViaFileInput(useCaptureHint: false);
  }

  final mediaDevices = html.window.navigator.mediaDevices;
  if (mediaDevices == null) {
    final isMobileBrowser = RegExp(
      r'Android|iPhone|iPad|iPod',
      caseSensitive: false,
    ).hasMatch(html.window.navigator.userAgent);
    if (isMobileBrowser || allowGalleryFallback) {
      return _pickViaFileInput(useCaptureHint: true);
    }
  }

  final stream = await _openFrontCameraStream(allowGalleryFallback: allowGalleryFallback);
  return _showWebcamCaptureModal(stream);
}

/// Menangkap rangkaian frame langsung dengan panduan gerakan kepala acak (anti-spoof layar HP/foto).
Future<List<String>?> captureLivenessFrames({
  required String instruction,
  required String challengeType,
}) async {
  final stream = await _openFrontCameraStream(allowGalleryFallback: false);
  return _showLivenessWebcamModal(
    stream: stream,
    instruction: instruction,
    challengeType: challengeType,
  );
}

Future<String?> _showWebcamCaptureModal(html.MediaStream stream) {
  final completer = Completer<String?>();
  late StreamSubscription<html.KeyboardEvent> keySub;

  final overlay = html.DivElement()
    ..style.position = 'fixed'
    ..style.top = '0'
    ..style.right = '0'
    ..style.bottom = '0'
    ..style.left = '0'
    ..style.zIndex = '2147483647'
    ..style.backgroundColor = 'rgba(15, 23, 42, 0.88)'
    ..style.display = 'flex'
    ..style.alignItems = 'center'
    ..style.justifyContent = 'center'
    ..style.padding = '16px'
    ..style.boxSizing = 'border-box'
    ..style.fontFamily = 'system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif';

  final card = html.DivElement()
    ..style.width = '100%'
    ..style.maxWidth = '400px'
    ..style.backgroundColor = '#ffffff'
    ..style.borderRadius = '24px'
    ..style.padding = '20px'
    ..style.boxSizing = 'border-box'
    ..style.boxShadow = '0 24px 48px rgba(0,0,0,0.4)'
    ..style.display = 'flex'
    ..style.flexDirection = 'column'
    ..style.gap = '14px';

  final header = html.DivElement()
    ..style.display = 'flex'
    ..style.alignItems = 'center'
    ..style.justifyContent = 'space-between';

  final title = html.DivElement()
    ..text = 'Kamera Selfie Biometrik'
    ..style.fontSize = '16px'
    ..style.fontWeight = '800'
    ..style.color = '#0f172a';

  final closeBtn = html.ButtonElement()
    ..text = '✕'
    ..style.border = 'none'
    ..style.background = '#f1f5f9'
    ..style.color = '#475569'
    ..style.width = '32px'
    ..style.height = '32px'
    ..style.borderRadius = '999px'
    ..style.cursor = 'pointer'
    ..style.fontSize = '14px'
    ..style.fontWeight = '700';

  header.children.addAll([title, closeBtn]);

  final previewWrap = html.DivElement()
    ..style.position = 'relative'
    ..style.width = '100%'
    ..style.aspectRatio = '3 / 4'
    ..style.maxHeight = '60vh'
    ..style.backgroundColor = '#111827'
    ..style.borderRadius = '18px'
    ..style.overflow = 'hidden';

  final video = html.VideoElement()
    ..autoplay = true
    ..muted = true
    ..setAttribute('playsinline', 'true')
    ..srcObject = stream
    ..style.width = '100%'
    ..style.height = '100%'
    ..style.objectFit = 'cover'
    ..style.transform = 'scaleX(-1)';

  final faceGuide = html.DivElement()
    ..style.position = 'absolute'
    ..style.top = '50%'
    ..style.left = '50%'
    ..style.width = '58%'
    ..style.height = '64%'
    ..style.transform = 'translate(-50%, -50%)'
    ..style.borderRadius = '50%'
    ..style.border = '2.5px dashed rgba(255, 255, 255, 0.75)'
    ..style.pointerEvents = 'none';

  previewWrap.children.addAll([video, faceGuide]);

  final hint = html.DivElement()
    ..text = 'Posisikan wajah lurus di dalam lingkaran lalu klik Ambil Foto.'
    ..style.fontSize = '12px'
    ..style.color = '#64748b'
    ..style.textAlign = 'center';

  final actions = html.DivElement()
    ..style.display = 'flex'
    ..style.gap = '10px';

  final cancelBtn = html.ButtonElement()
    ..text = 'Batal'
    ..style.flex = '1'
    ..style.padding = '12px 14px'
    ..style.borderRadius = '12px'
    ..style.border = '1px solid #cbd5e1'
    ..style.backgroundColor = '#ffffff'
    ..style.color = '#475569'
    ..style.fontWeight = '700'
    ..style.fontSize = '14px'
    ..style.cursor = 'pointer';

  final captureBtn = html.ButtonElement()
    ..text = 'Ambil Foto'
    ..style.flex = '2'
    ..style.padding = '12px 16px'
    ..style.borderRadius = '12px'
    ..style.border = 'none'
    ..style.backgroundColor = '#dc2626'
    ..style.color = '#ffffff'
    ..style.fontWeight = '800'
    ..style.fontSize = '14px'
    ..style.cursor = 'pointer';

  actions.children.addAll([cancelBtn, captureBtn]);
  card.children.addAll([header, previewWrap, hint, actions]);
  overlay.children.add(card);
  html.document.body?.append(overlay);

  void cleanupAndFinish(String? result) {
    if (completer.isCompleted) return;
    keySub.cancel();
    for (final track in stream.getTracks()) {
      track.stop();
    }
    overlay.remove();
    completer.complete(result);
  }

  video.play();

  closeBtn.onClick.listen((_) => cleanupAndFinish(null));
  cancelBtn.onClick.listen((_) => cleanupAndFinish(null));
  keySub = html.window.onKeyDown.listen((event) {
    if (event.key == 'Escape') {
      cleanupAndFinish(null);
    }
  });

  captureBtn.onClick.listen((_) {
    if (video.videoWidth <= 0 || video.videoHeight <= 0) {
      hint.text = 'Menunggu kamera siap... coba klik lagi sebentar.';
      hint.style.color = '#dc2626';
      return;
    }
    cleanupAndFinish(_grabVideoFrameDataUrl(video));
  });

  return completer.future;
}

Future<List<String>?> _showLivenessWebcamModal({
  required html.MediaStream stream,
  required String instruction,
  required String challengeType,
}) {
  final completer = Completer<List<String>?>();
  late StreamSubscription<html.KeyboardEvent> keySub;
  bool cancelled = false;
  bool scanning = false;

  final overlay = html.DivElement()
    ..style.position = 'fixed'
    ..style.top = '0'
    ..style.right = '0'
    ..style.bottom = '0'
    ..style.left = '0'
    ..style.zIndex = '2147483647'
    ..style.backgroundColor = 'rgba(15, 23, 42, 0.90)'
    ..style.display = 'flex'
    ..style.alignItems = 'center'
    ..style.justifyContent = 'center'
    ..style.padding = '16px'
    ..style.boxSizing = 'border-box'
    ..style.fontFamily = 'system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif';

  final card = html.DivElement()
    ..style.width = '100%'
    ..style.maxWidth = '420px'
    ..style.backgroundColor = '#ffffff'
    ..style.borderRadius = '24px'
    ..style.padding = '20px'
    ..style.boxSizing = 'border-box'
    ..style.boxShadow = '0 24px 48px rgba(0,0,0,0.42)'
    ..style.display = 'flex'
    ..style.flexDirection = 'column'
    ..style.gap = '12px';

  final header = html.DivElement()
    ..style.display = 'flex'
    ..style.alignItems = 'center'
    ..style.justifyContent = 'space-between';

  final titleWrap = html.DivElement();
  final title = html.DivElement()
    ..text = 'Uji Keaktifan Wajah (3D Liveness)'
    ..style.fontSize = '15.5px'
    ..style.fontWeight = '800'
    ..style.color = '#0f172a';
  final subtitle = html.DivElement()
    ..text = 'Anti-foto cetak & anti-layar ponsel'
    ..style.fontSize = '11.5px'
    ..style.fontWeight = '600'
    ..style.color = '#64748b';
  titleWrap.children.addAll([title, subtitle]);

  final closeBtn = html.ButtonElement()
    ..text = '✕'
    ..style.border = 'none'
    ..style.background = '#f1f5f9'
    ..style.color = '#475569'
    ..style.width = '32px'
    ..style.height = '32px'
    ..style.borderRadius = '999px'
    ..style.cursor = 'pointer'
    ..style.fontSize = '14px'
    ..style.fontWeight = '700';

  header.children.addAll([titleWrap, closeBtn]);

  final instructionBanner = html.DivElement()
    ..text = 'Instruksi: $instruction'
    ..style.padding = '10px 12px'
    ..style.borderRadius = '12px'
    ..style.backgroundColor = '#fef2f2'
    ..style.border = '1px solid #fecaca'
    ..style.color = '#991b1b'
    ..style.fontSize = '12.5px'
    ..style.fontWeight = '700'
    ..style.textAlign = 'center';

  final previewWrap = html.DivElement()
    ..style.position = 'relative'
    ..style.width = '100%'
    ..style.aspectRatio = '3 / 4'
    ..style.maxHeight = '52vh'
    ..style.backgroundColor = '#111827'
    ..style.borderRadius = '18px'
    ..style.overflow = 'hidden';

  final video = html.VideoElement()
    ..autoplay = true
    ..muted = true
    ..setAttribute('playsinline', 'true')
    ..srcObject = stream
    ..style.width = '100%'
    ..style.height = '100%'
    ..style.objectFit = 'cover'
    ..style.transform = 'scaleX(-1)';

  final faceGuide = html.DivElement()
    ..style.position = 'absolute'
    ..style.top = '50%'
    ..style.left = '50%'
    ..style.width = '58%'
    ..style.height = '64%'
    ..style.transform = 'translate(-50%, -50%)'
    ..style.borderRadius = '50%'
    ..style.border = '3px dashed rgba(255, 255, 255, 0.85)'
    ..style.transition = 'border-color 0.25s ease'
    ..style.pointerEvents = 'none';

  final stepOverlay = html.DivElement()
    ..text = 'Siap memindai (±2,5 detik)'
    ..style.position = 'absolute'
    ..style.left = '12px'
    ..style.right = '12px'
    ..style.bottom = '12px'
    ..style.padding = '8px 12px'
    ..style.borderRadius = '10px'
    ..style.backgroundColor = 'rgba(15, 23, 42, 0.78)'
    ..style.color = '#ffffff'
    ..style.fontSize = '12px'
    ..style.fontWeight = '700'
    ..style.textAlign = 'center';

  previewWrap.children.addAll([video, faceGuide, stepOverlay]);

  final progressTrack = html.DivElement()
    ..style.width = '100%'
    ..style.height = '7px'
    ..style.borderRadius = '999px'
    ..style.backgroundColor = '#e2e8f0'
    ..style.overflow = 'hidden';

  final progressBar = html.DivElement()
    ..style.width = '0%'
    ..style.height = '100%'
    ..style.borderRadius = '999px'
    ..style.backgroundColor = '#dc2626'
    ..style.transition = 'width 0.25s ease, background-color 0.25s ease';

  progressTrack.children.add(progressBar);

  final hint = html.DivElement()
    ..text = 'Posisikan wajah di tengah lingkaran (±30–50 cm), klik Mulai Scan, lalu ikuti instruksi.'
    ..style.fontSize = '11.5px'
    ..style.color = '#64748b'
    ..style.textAlign = 'center';

  final actions = html.DivElement()
    ..style.display = 'flex'
    ..style.gap = '10px';

  final cancelBtn = html.ButtonElement()
    ..text = 'Batal'
    ..style.flex = '1'
    ..style.padding = '12px 14px'
    ..style.borderRadius = '12px'
    ..style.border = '1px solid #cbd5e1'
    ..style.backgroundColor = '#ffffff'
    ..style.color = '#475569'
    ..style.fontWeight = '700'
    ..style.fontSize = '14px'
    ..style.cursor = 'pointer';

  final startBtn = html.ButtonElement()
    ..text = 'Mulai Scan Liveness'
    ..style.flex = '2'
    ..style.padding = '12px 16px'
    ..style.borderRadius = '12px'
    ..style.border = 'none'
    ..style.backgroundColor = '#dc2626'
    ..style.color = '#ffffff'
    ..style.fontWeight = '800'
    ..style.fontSize = '14px'
    ..style.cursor = 'pointer';

  actions.children.addAll([cancelBtn, startBtn]);
  card.children.addAll([header, instructionBanner, previewWrap, progressTrack, hint, actions]);
  overlay.children.add(card);
  html.document.body?.append(overlay);

  void cleanupAndFinish(List<String>? result) {
    cancelled = true;
    if (completer.isCompleted) return;
    keySub.cancel();
    for (final track in stream.getTracks()) {
      track.stop();
    }
    overlay.remove();
    completer.complete(result);
  }

  video.play();

  closeBtn.onClick.listen((_) => cleanupAndFinish(null));
  cancelBtn.onClick.listen((_) => cleanupAndFinish(null));
  keySub = html.window.onKeyDown.listen((event) {
    if (event.key == 'Escape') {
      cleanupAndFinish(null);
    }
  });

  startBtn.onClick.listen((_) async {
    if (scanning) return;
    if (video.videoWidth <= 0 || video.videoHeight <= 0) {
      hint.text = 'Menunggu kamera siap... coba klik lagi sebentar.';
      hint.style.color = '#dc2626';
      return;
    }

    scanning = true;
    startBtn.disabled = true;
    startBtn.text = 'Memindai...';
    startBtn.style.opacity = '0.7';

    final frames = <String>[];

    // Fase 1: Tangkap wajah menghadap LURUS ke kamera.
    faceGuide.style.border = '3px solid #06b6d4';
    stepOverlay.text = 'LANGKAH 1/2: Hadap LURUS ke kamera...';
    stepOverlay.style.backgroundColor = 'rgba(6, 182, 212, 0.88)';
    progressBar.style.width = '20%';
    await Future.delayed(const Duration(milliseconds: 220));
    if (cancelled) return;
    frames.add(_grabVideoFrameDataUrl(video));

    await Future.delayed(const Duration(milliseconds: 380));
    if (cancelled) return;
    frames.add(_grabVideoFrameDataUrl(video));
    progressBar.style.width = '40%';

    // Fase 2: Minta gerakan kepala acak (tengok / angguk) dan tangkap rangkaian pose 3D.
    final motionLabel = challengeType == 'nod_head'
        ? 'LANGKAH 2/2: Anggukkan kepala NAIK-TURUN sekarang!'
        : 'LANGKAH 2/2: Palingkan kepala perlahan ke KIRI / KANAN sekarang!';
    faceGuide.style.border = '3px solid #f59e0b';
    stepOverlay.text = motionLabel;
    stepOverlay.style.backgroundColor = 'rgba(217, 119, 6, 0.92)';
    instructionBanner.text = motionLabel;
    instructionBanner.style.backgroundColor = '#fffbeb';
    instructionBanner.style.border = '1px solid #fcd34d';
    instructionBanner.style.color = '#92400e';

    for (var step = 0; step < 3; step++) {
      await Future.delayed(const Duration(milliseconds: 620));
      if (cancelled) return;
      frames.add(_grabVideoFrameDataUrl(video));
      progressBar.style.width = '${60 + (step * 20)}%';
    }

    faceGuide.style.border = '3px solid #10b981';
    progressBar.style.backgroundColor = '#10b981';
    progressBar.style.width = '100%';
    stepOverlay.text = 'Selesai! Memverifikasi keaktifan 3D...';
    stepOverlay.style.backgroundColor = 'rgba(16, 185, 129, 0.92)';
    await Future.delayed(const Duration(milliseconds: 180));
    cleanupAndFinish(frames);
  });

  return completer.future;
}

Future<String?> _pickViaFileInput({required bool useCaptureHint}) {
  final completer = Completer<String?>();
  final input = html.FileUploadInputElement()..accept = 'image/*';

  if (useCaptureHint) {
    input.setAttribute('capture', 'user');
  }

  late StreamSubscription<html.Event> changeSub;
  late StreamSubscription<html.Event> focusSub;

  void finish(String? value) {
    if (!completer.isCompleted) {
      changeSub.cancel();
      focusSub.cancel();
      completer.complete(value);
    }
  }

  changeSub = input.onChange.listen((_) {
    final files = input.files;
    if (files != null && files.isNotEmpty) {
      final file = files.first;
      final reader = html.FileReader();
      reader.readAsDataUrl(file);
      reader.onLoadEnd.listen((_) {
        final result = reader.result;
        finish(result is String ? result : null);
      });
    } else {
      finish(null);
    }
  });

  focusSub = html.window.onFocus.listen((_) {
    Future.delayed(const Duration(milliseconds: 500), () {
      if (!completer.isCompleted && (input.files == null || input.files!.isEmpty)) {
        finish(null);
      }
    });
  });

  input.click();
  return completer.future;
}
