import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/auth_background.dart';
import '../../../core/widgets/cat_logo.dart';
import '../auth_route.dart';
import '../widgets/onboarding_scenes.dart';
import 'login_screen.dart';
import 'role_screen.dart';

class _Slide {
  const _Slide(this.title, this.body);

  final String title;
  final String body;
}

const _slides = [
  _Slide(
    'Makanan dari warung sekitar, tanpa keliling',
    'Lihat menu kantin dan warung di dekatmu, lengkap dengan harga dan jarak. Tinggal pilih.',
  ),
  _Slide(
    'Pesan sekali, pantau sampai selesai',
    'Bayar di aplikasi, lalu ikuti status pesananmu dari diterima, disiapkan, diantar, sampai tiba.',
  ),
  _Slide(
    'Diantar kurir atau ambil sendiri',
    'Pilih diantar ke alamatmu, atau ambil langsung di warung supaya tidak perlu menunggu.',
  ),
  _Slide(
    'Punya warung? Kelola dari ponsel',
    'Terima pesanan, atur menu dan stok, lalu lihat pendapatan harianmu di satu tempat.',
  ),
];

/// Posisi halaman saat ini (pecahan selama digeser).
double _pageOf(PageController c, int fallback) {
  if (c.hasClients && c.position.haveDimensions) {
    return c.page ?? fallback.toDouble();
  }
  return fallback.toDouble();
}

/// Pembuka aplikasi: logo muncul sebentar (sambil sesi dicek), lalu layar
/// berubah menjadi pengenalan aplikasi layar penuh empat halaman.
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
    duration: const Duration(milliseconds: 1800),
  );
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  );
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );
  final PageController _pages = PageController();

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
  late final Animation<double> _word = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.40, 0.75, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _splashOut = CurvedAnimation(
    parent: _reveal,
    curve: const Interval(0.0, 0.45, curve: Curves.easeInCubic),
  );
  late final Animation<double> _stage = CurvedAnimation(
    parent: _reveal,
    curve: const Interval(0.30, 0.85, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _sheet = CurvedAnimation(
    parent: _reveal,
    curve: const Interval(0.40, 1.0, curve: Curves.easeOutCubic),
  );

  int _page = 0;

  @override
  void initState() {
    super.initState();
    _intro.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _idle.repeat();
        _maybeReveal();
      }
    });
    // Kedipan logo hanya perlu saat splash; hentikan setelah halaman tampil.
    _reveal.addStatusListener((status) {
      if (status == AnimationStatus.completed) _idle.stop();
    });
    _intro.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.of(context).disableAnimations;
    if (still) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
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
    _loop.dispose();
    _pages.dispose();
    super.dispose();
  }

  double _idleWink() {
    final v = _idle.value;
    if (v < 0.90 || v > 0.96) return 1;
    final k = (v - 0.90) / 0.06;
    return 1 - math.sin(k * math.pi);
  }

  bool get _last => _page == _slides.length - 1;

  void _goTo(int page) {
    _pages.animateToPage(
      page,
      duration: const Duration(milliseconds: 460),
      curve: Curves.easeOutCubic,
    );
  }

  void _next() {
    if (_last) {
      _start();
    } else {
      _goTo(_page + 1);
    }
  }

  void _start() {
    Navigator.of(context).push(
      authRoute(RoleScreen(onAuthenticated: widget.onAuthenticated)),
    );
  }

  void _login() {
    Navigator.of(context).push(
      authRoute(LoginScreen(onAuthenticated: widget.onAuthenticated)),
    );
  }

  /// Pita merah melengkung di atas: logo, nama, dan "Lewati".
  Widget _band(double top) {
    return SizedBox(
      height: top + 64,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
        child: AuthBackground(
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, top, 12, 0),
            child: Center(
              child: Row(
                children: [
                  const Hero(tag: 'brand-logo', child: CatLogo(size: 36)),
                  const SizedBox(width: 10),
                  const _Wordmark(size: 15, spacing: 1.4),
                  const Spacer(),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 220),
                    opacity: _last ? 0 : 1,
                    child: IgnorePointer(
                      ignoring: _last,
                      child: TextButton(
                        onPressed: () => _goTo(_slides.length - 1),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                        ),
                        child: const Text(
                          'Lewati',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _controls(double bottom) {
    return Padding(
      padding: EdgeInsets.fromLTRB(28, 0, 28, bottom + 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: _Dots(
              controller: _pages,
              count: _slides.length,
              onJump: _goTo,
            ),
          ),
          const SizedBox(height: 12),
          _PillButton(label: _last ? 'Mulai' : 'Lanjut', onTap: _next),
          SizedBox(
            height: 40,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 250),
              opacity: _last ? 1 : 0,
              child: IgnorePointer(
                ignoring: !_last,
                child: Center(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _login,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Text.rich(
                        TextSpan(
                          style: TextStyle(color: muted, fontSize: 13),
                          children: [
                            TextSpan(text: 'Sudah punya akun? '),
                            TextSpan(
                              text: 'Masuk',
                              style: TextStyle(
                                color: authRed,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final still = media.disableAnimations;
    final top = media.padding.top;
    final bottom = media.padding.bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: authRed,
        body: AuthBackground(
          child: Stack(
            children: [
              // Layar pengenalan penuh.
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _reveal,
                  builder: (context, child) => IgnorePointer(
                    ignoring: _sheet.value < 0.95,
                    child: Opacity(
                      opacity: _stage.value,
                      child: Transform.translate(
                        offset: Offset(0, (1 - _sheet.value) * 40),
                        child: child,
                      ),
                    ),
                  ),
                  child: MediaQuery.withClampedTextScaling(
                    minScaleFactor: 1,
                    maxScaleFactor: 1.2,
                    child: ColoredBox(
                      color: Colors.white,
                      child: Column(
                        children: [
                          _band(top),
                          Expanded(
                            child: PageView.builder(
                              controller: _pages,
                              itemCount: _slides.length,
                              onPageChanged: (value) =>
                                  setState(() => _page = value),
                              itemBuilder: (context, i) => _OnboardingPage(
                                index: i,
                                controller: _pages,
                                loop: _loop,
                                still: still,
                              ),
                            ),
                          ),
                          _controls(bottom),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Splash: logo besar di tengah, naik dan memudar saat reveal.
              AnimatedBuilder(
                animation: Listenable.merge([_intro, _reveal, _idle]),
                builder: (context, _) {
                  final introDone = _intro.isCompleted;
                  final wink = introDone ? _idleWink() : _wink.value;
                  final alpha =
                      (1 - _splashOut.value).clamp(0.0, 1.0).toDouble();
                  if (alpha <= 0) return const SizedBox.shrink();

                  return Positioned.fill(
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: alpha,
                        child: Transform.translate(
                          offset: Offset(0, -_splashOut.value * 60),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Opacity(
                                  opacity:
                                      _fade.value.clamp(0.0, 1.0).toDouble(),
                                  child: Transform.scale(
                                    scale: 0.55 + 0.45 * _appear.value,
                                    child: CatLogo(size: 136, wink: wink),
                                  ),
                                ),
                                const SizedBox(height: 18),
                                Opacity(
                                  opacity: _word.value,
                                  child: Transform.translate(
                                    offset: Offset(0, (1 - _word.value) * 10),
                                    child: const _Wordmark(
                                      size: 31,
                                      spacing: 2.2,
                                    ),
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
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Satu halaman: ilustrasi besar di atas, judul dan deskripsi di bawahnya.
/// Ilustrasi bergeser lebih jauh dari teks saat digeser (paralaks).
class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({
    required this.index,
    required this.controller,
    required this.loop,
    required this.still,
  });

  final int index;
  final PageController controller;
  final Animation<double> loop;
  final bool still;

  @override
  Widget build(BuildContext context) {
    final slide = _slides[index];
    final width = MediaQuery.of(context).size.width;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final d =
            (index - _pageOf(controller, index)).clamp(-1.0, 1.0).toDouble();
        final a = d.abs();

        return Opacity(
          opacity: (1 - a * 1.1).clamp(0.0, 1.0).toDouble(),
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Transform.translate(
                    offset: Offset(d * width * 0.22, 0),
                    child: SceneIllustration(
                      index: index,
                      loop: loop,
                      still: still,
                    ),
                  ),
                ),
              ),
              // Tinggi teks dibuat tetap supaya ilustrasi tidak berubah ukuran.
              Transform.translate(
                offset: Offset(d * width * 0.08, 0),
                child: SizedBox(
                  height: 152,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          slide.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: ink,
                            fontSize: 24,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          slide.body,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: muted,
                            fontSize: 14.5,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Indikator halaman: titik aktif memanjang mengikuti posisi geser.
class _Dots extends StatelessWidget {
  const _Dots({
    required this.controller,
    required this.count,
    required this.onJump,
  });

  final PageController controller;
  final int count;
  final ValueChanged<int> onJump;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final page = _pageOf(controller, 0);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < count; i++)
              Builder(
                builder: (context) {
                  final k = (1 - (i - page).abs()).clamp(0.0, 1.0).toDouble();
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onJump(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 8,
                      ),
                      child: Container(
                        width: 8 + 16 * k,
                        height: 8,
                        decoration: BoxDecoration(
                          color: Color.lerp(
                            const Color(0xFFE8D2CE),
                            authRed,
                            k,
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class _PillButton extends StatefulWidget {
  const _PillButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_PillButton> createState() => _PillButtonState();
}

class _PillButtonState extends State<_PillButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? 0.97 : 1,
          duration: const Duration(milliseconds: 110),
          child: Container(
            height: 54,
            decoration: BoxDecoration(
              color: authRed,
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: authRed.withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Row(
                  key: ValueKey(widget.label),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.size, required this.spacing});

  final double size;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w800,
          letterSpacing: spacing,
        ),
        children: const [
          TextSpan(text: 'LAPAR', style: TextStyle(color: Colors.white)),
          TextSpan(text: 'BET', style: TextStyle(color: authPinkSoft)),
        ],
      ),
    );
  }
}