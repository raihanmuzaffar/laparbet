import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/auth_background.dart';
import '../../../core/widgets/cat_logo.dart';
import '../auth_route.dart';
import '../widgets/auth_button.dart';
import 'role_screen.dart';

/// Splash + welcome dalam satu layar: logo muncul dan berkedip, lalu naik
/// ke atas saat pengecekan sesi selesai dan tombol "Mulai" tampil.
class IntroScreen extends StatefulWidget {
  const IntroScreen({
    super.key,
    required this.ready,
    required this.onAuthenticated,
  });

  /// true setelah pengecekan sesi tersimpan selesai.
  final bool ready;
  final AuthenticatedCallback onAuthenticated;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  );

  late final Animation<double> _appear = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.0, 0.45, curve: Curves.easeOutBack),
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.0, 0.25, curve: Curves.easeOut),
  );
  late final Animation<double> _wink = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.50, 0.72, curve: Curves.easeInOut),
  );
  late final Animation<double> _twitch = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.72, 1.0, curve: Curves.linear),
  );
  late final Animation<double> _word = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.40, 0.75, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _move = CurvedAnimation(
    parent: _reveal,
    curve: const Interval(0.0, 0.7, curve: Curves.easeInOutCubic),
  );
  late final Animation<double> _body = CurvedAnimation(
    parent: _reveal,
    curve: const Interval(0.35, 1.0, curve: Curves.easeOutCubic),
  );

  @override
  void initState() {
    super.initState();
    _intro.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _idle.repeat();
        _maybeReveal();
      }
    });
    _intro.forward();
  }

  @override
  void didUpdateWidget(IntroScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybeReveal();
  }

  void _maybeReveal() {
    if (mounted &&
        widget.ready &&
        _intro.isCompleted &&
        _reveal.value == 0 &&
        !_reveal.isAnimating) {
      _reveal.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _reveal.dispose();
    _idle.dispose();
    super.dispose();
  }

  /// Kedipan kecil berkala setelah intro selesai.
  double _idleWink() {
    final v = _idle.value;
    if (v < 0.90 || v > 0.96) return 1;
    final k = (v - 0.90) / 0.06;
    return 1 - math.sin(k * math.pi);
  }

  void _start() {
    Navigator.of(context).push(
      authRoute(RoleScreen(onAuthenticated: widget.onAuthenticated)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: authRed,
      body: AuthBackground(
        child: SafeArea(
          child: AnimatedBuilder(
            animation: Listenable.merge([_intro, _reveal, _idle]),
            builder: (context, _) {
              final introDone = _intro.isCompleted;
              final wink = introDone ? _idleWink() : _wink.value;
              final twitch =
                  introDone ? 0.0 : math.sin(_twitch.value * math.pi * 2);
              final scale = 0.55 + 0.45 * _appear.value;

              return Stack(
                children: [
                  Align(
                    alignment: Alignment(0, -0.38 * _move.value),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Opacity(
                          opacity: _fade.value.clamp(0.0, 1.0).toDouble(),
                          child: Transform.scale(
                            scale: scale,
                            child: Hero(
                              tag: 'brand-logo',
                              child: CatLogo(
                                size: 136,
                                wink: wink,
                                twitch: twitch,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Opacity(
                          opacity: _word.value,
                          child: Transform.translate(
                            offset: Offset(0, (1 - _word.value) * 10),
                            child: const _Wordmark(),
                          ),
                        ),
                        const SizedBox(height: 22),
                        AnimatedOpacity(
                          duration: const Duration(milliseconds: 300),
                          opacity: introDone && !widget.ready ? 1 : 0,
                          child: const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 32,
                    right: 32,
                    bottom: 36,
                    child: IgnorePointer(
                      ignoring: _body.value < 0.9,
                      child: Opacity(
                        opacity: _body.value,
                        child: Transform.translate(
                          offset: Offset(0, (1 - _body.value) * 26),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Selamat datang di LAPARBET',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                'Aplikasi pesan makanan online',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.78),
                                  fontSize: 12.5,
                                ),
                              ),
                              const SizedBox(height: 20),
                              AuthButton(
                                label: 'MULAI',
                                style: AuthButtonStyle.white,
                                onPressed: _start,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) {
    return const Text.rich(
      TextSpan(
        style: TextStyle(
          fontSize: 31,
          fontWeight: FontWeight.w800,
          letterSpacing: 2.2,
        ),
        children: [
          TextSpan(text: 'LAPAR', style: TextStyle(color: Colors.white)),
          TextSpan(text: 'BET', style: TextStyle(color: authPinkSoft)),
        ],
      ),
    );
  }
}
