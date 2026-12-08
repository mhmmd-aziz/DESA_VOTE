import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../../core/api_service.dart';
import '../auth/login_screen.dart';
import '../dashboard/dashboard_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _hasNavigated = false;
  bool _isFadingOut = false;
  Timer? _fallbackTimer;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    try {
      final controller = VideoPlayerController.asset('assets/videos/splashscreen.mp4');
      _controller = controller;

      await controller.initialize();

      if (!mounted) return;

      await controller.setVolume(0.0);
      await controller.setLooping(false);
      await controller.play();

      setState(() {
        _isInitialized = true;
      });

      controller.addListener(_videoListener);

      final duration = controller.value.duration;
      final safetyDuration = duration > Duration.zero
          ? duration + const Duration(milliseconds: 500)
          : const Duration(seconds: 10);
      _fallbackTimer = Timer(safetyDuration, () {
        if (!_hasNavigated) {
          _navigateNext();
        }
      });
    } catch (e) {
      if (kDebugMode) {
        print('Error initializing splash video: $e');
      }
      _fallbackTimer = Timer(const Duration(seconds: 3), () {
        if (!_hasNavigated) {
          _navigateNext();
        }
      });
    }
  }

  void _videoListener() {
    final controller = _controller;
    if (controller != null &&
        controller.value.isInitialized &&
        !_hasNavigated &&
        controller.value.duration > Duration.zero) {
      final position = controller.value.position;
      final duration = controller.value.duration;
      if (position >= duration - const Duration(milliseconds: 300) ||
          position >= duration) {
        _navigateNext();
      }
    }
  }

  Future<void> _navigateNext() async {
    if (_hasNavigated) return;
    _hasNavigated = true;

    _fallbackTimer?.cancel();

    // Periksa sesi login tersimpan ("Keep me signed in").
    Widget targetScreen = const LoginScreen();
    final rememberMe = await ApiService.getRememberMe();
    final token = await ApiService.getToken();
    if (rememberMe && token != null && token.isNotEmpty) {
      final profileRes = await ApiService.getMyProfile();
      if (profileRes['success'] == true) {
        targetScreen = const DashboardScreen();
      } else if (profileRes['statusCode'] == 401 || profileRes['statusCode'] == 403) {
        await ApiService.clearAuth();
      }
    } else if (!rememberMe && token != null) {
      await ApiService.clearAuth();
    }

    if (mounted) {
      setState(() {
        _isFadingOut = true;
      });
    }

    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    );

    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => targetScreen,
        transitionDuration: const Duration(milliseconds: 800),
        reverseTransitionDuration: const Duration(milliseconds: 500),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curvedAnim = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );

          final fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
            CurvedAnimation(
              parent: animation,
              curve: const Interval(0.0, 0.75, curve: Curves.easeIn),
            ),
          );

          final scaleAnimation = Tween<double>(begin: 0.95, end: 1.0).animate(curvedAnim);

          final slideAnimation = Tween<Offset>(
            begin: const Offset(0.0, 0.025),
            end: Offset.zero,
          ).animate(curvedAnim);

          return FadeTransition(
            opacity: fadeAnimation,
            child: SlideTransition(
              position: slideAnimation,
              child: ScaleTransition(
                scale: scaleAnimation,
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _controller?.removeListener(_videoListener);
    _controller?.dispose();
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: [SystemUiOverlay.top, SystemUiOverlay.bottom],
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_isInitialized && controller != null && controller.value.isInitialized)
            SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: controller.value.size.width > 0 ? controller.value.size.width : 1080,
                  height: controller.value.size.height > 0 ? controller.value.size.height : 1920,
                  child: VideoPlayer(controller),
                ),
              ),
            )
          else
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 130,
                    height: 130,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFDC2626).withValues(alpha: 0.2),
                          blurRadius: 30,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Image.asset(
                      'assets/images/logo.png',
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => const Icon(
                        Icons.how_to_vote_rounded,
                        size: 60,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                ],
              ),
            ),

          // Tombol lewati intro agar pemilih tidak wajib menunggu video sampai habis
          Positioned(
            top: MediaQuery.of(context).padding.top + 14,
            right: 18,
            child: GestureDetector(
              onTap: _navigateNext,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Lewati',
                      style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    SizedBox(width: 4),
                    Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 11),
                  ],
                ),
              ),
            ),
          ),

          IgnorePointer(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 350),
              opacity: _isFadingOut ? 1.0 : 0.0,
              curve: Curves.easeOut,
              child: const ColoredBox(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
