import 'package:flutter/material.dart';

class WelcomeOnboardingScreen extends StatefulWidget {
  const WelcomeOnboardingScreen({super.key});

  @override
  State<WelcomeOnboardingScreen> createState() =>
      _WelcomeOnboardingScreenState();
}

class _WelcomeOnboardingScreenState extends State<WelcomeOnboardingScreen>
    with SingleTickerProviderStateMixin {
  final PageController _pageController = PageController();
  late final AnimationController _pulseCtrl;
  int _currentPage = 0;

  final List<_OnboardingSlide> _slides = const [
    _OnboardingSlide(
      badge: 'LANGKAH 1 • OTOMATISASI',
      title: 'Impor Jadwal & Auto-Login',
      description:
          'Tarik seluruh jadwal kuliah langsung dari SIMKULIAH UNSAM dan masuk halaman absensi otomatis tanpa ketik NIM & password berulang kali.',
      icon: Icons.cloud_download_rounded,
      accentColor: Color(0xFFF59E0B),
    ),
    _OnboardingSlide(
      badge: 'LANGKAH 2 • ANTI-TELAT',
      title: 'Alarm Tepat Waktu & Reschedule',
      description:
          'Dapatkan dering pengingat tepat saat kelas dimulai, lengkap dengan fitur Reschedule Cepat saat dosen mengubah jam kuliah.',
      icon: Icons.alarm_on_rounded,
      accentColor: Color(0xFF38BDF8),
    ),
    _OnboardingSlide(
      badge: 'LANGKAH 3 • PANTAU PRESENSI',
      title: 'Jaga Batas Aman 75%',
      description:
          'Status absen harian tercatat otomatis di beranda dan persentase kehadiran tiap mata kuliah terpantau agar selalu memenuhi syarat ujian.',
      icon: Icons.verified_user_rounded,
      accentColor: Color(0xFF4ADE80),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  void _nextOrFinish() {
    if (_currentPage < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      );
    } else {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _currentPage == _slides.length - 1;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0F172A), Color(0xFF172554), Color(0xFF1E3A8A)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 16, 0),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.bolt_rounded,
                              size: 15, color: Color(0xFFFBBF24)),
                          SizedBox(width: 4),
                          Text(
                            'SiapAbsen UNSAM',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text(
                        'Lewati',
                        style: TextStyle(
                          color: Color(0xFFCBD5E1),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  physics: const BouncingScrollPhysics(),
                  itemCount: _slides.length,
                  onPageChanged: (idx) => setState(() => _currentPage = idx),
                  itemBuilder: (context, idx) {
                    final slide = _slides[idx];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedBuilder(
                            animation: _pulseCtrl,
                            builder: (context, _) {
                              final scale = 1.0 + (_pulseCtrl.value * 0.06);
                              return Transform.scale(
                                scale: scale,
                                child: Container(
                                  width: 124,
                                  height: 124,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: slide.accentColor
                                        .withValues(alpha: 0.14),
                                    border: Border.all(
                                      color: slide.accentColor
                                          .withValues(alpha: 0.45),
                                      width: 2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: slide.accentColor
                                            .withValues(alpha: 0.25),
                                        blurRadius: 28,
                                        spreadRadius: 4,
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    slide.icon,
                                    size: 56,
                                    color: slide.accentColor,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 34),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: slide.accentColor.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              slide.badge,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: slide.accentColor,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            slide.title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            slide.description,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14.5,
                              color: Color(0xFFCBD5E1),
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(_slides.length, (idx) {
                        final active = idx == _currentPage;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 240),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          height: 8,
                          width: active ? 26 : 8,
                          decoration: BoxDecoration(
                            color: active
                                ? const Color(0xFFF59E0B)
                                : Colors.white.withValues(alpha: 0.28),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFF59E0B),
                          foregroundColor: const Color(0xFF0F172A),
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 0,
                        ),
                        icon: Icon(
                          isLast
                              ? Icons.explore_rounded
                              : Icons.arrow_forward_rounded,
                        ),
                        label: Text(
                          isLast ? 'Mulai Tur Interaktif' : 'Lanjut',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        onPressed: _nextOrFinish,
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
}

class _OnboardingSlide {
  final String badge;
  final String title;
  final String description;
  final IconData icon;
  final Color accentColor;

  const _OnboardingSlide({
    required this.badge,
    required this.title,
    required this.description,
    required this.icon,
    required this.accentColor,
  });
}

class CoachMarkStep {
  final GlobalKey targetKey;
  final String title;
  final String description;
  final IconData icon;

  const CoachMarkStep({
    required this.targetKey,
    required this.title,
    required this.description,
    required this.icon,
  });
}

class CoachMarkOverlay extends StatefulWidget {
  final List<CoachMarkStep> steps;
  final VoidCallback onFinish;

  const CoachMarkOverlay({
    super.key,
    required this.steps,
    required this.onFinish,
  });

  @override
  State<CoachMarkOverlay> createState() => _CoachMarkOverlayState();
}

class _CoachMarkOverlayState extends State<CoachMarkOverlay>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  Rect? _prevRect;
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  Rect? _resolveTargetRect(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return null;
    final renderObj = ctx.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return null;
    final topLeft = renderObj.localToGlobal(Offset.zero);
    return (topLeft & renderObj.size).inflate(6);
  }

  void _nextStep(Rect? currentRect) {
    if (_index < widget.steps.length - 1) {
      setState(() {
        _prevRect = currentRect;
        _index++;
      });
    } else {
      widget.onFinish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_index];
    final targetRect = _resolveTargetRect(step.targetKey);
    final screenSize = MediaQuery.of(context).size;
    final isLast = _index == widget.steps.length - 1;

    final placeBelow = targetRect == null
        ? true
        : (screenSize.height - targetRect.bottom) >= 225;

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          TweenAnimationBuilder<Rect?>(
            key: ValueKey('spotlight_$_index'),
            tween: RectTween(
              begin: _prevRect ?? targetRect,
              end: targetRect,
            ),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            builder: (context, animatedRect, _) {
              return AnimatedBuilder(
                animation: _pulseCtrl,
                builder: (context, _) {
                  return CustomPaint(
                    size: screenSize,
                    painter: _SpotlightPainter(
                      holeRect: animatedRect,
                      pulseValue: _pulseCtrl.value,
                    ),
                  );
                },
              );
            },
          ),
          Positioned(
            left: 18,
            right: 18,
            top: placeBelow
                ? ((targetRect?.bottom ?? (screenSize.height * 0.35)) + 14)
                : null,
            bottom: !placeBelow
                ? (screenSize.height - (targetRect?.top ?? 200) + 14)
                : null,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.06),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: Container(
                key: ValueKey('card_$_index'),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      blurRadius: 22,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF1E3A8A).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            step.icon,
                            size: 20,
                            color: const Color(0xFF1E3A8A),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'PANDUAN ${_index + 1} / ${widget.steps.length}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFB45309),
                            ),
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: widget.onFinish,
                          child: const Text(
                            'Tutup',
                            style: TextStyle(
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      step.title,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      step.description,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF475569),
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Row(
                          children: List.generate(widget.steps.length, (i) {
                            final aktif = i == _index;
                            return Container(
                              margin: const EdgeInsets.only(right: 5),
                              width: aktif ? 18 : 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: aktif
                                    ? const Color(0xFF1E3A8A)
                                    : const Color(0xFFCBD5E1),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            );
                          }),
                        ),
                        const Spacer(),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1E3A8A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => _nextStep(targetRect),
                          child: Text(
                            isLast ? 'Selesai' : 'Lanjut',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  final Rect? holeRect;
  final double pulseValue;

  _SpotlightPainter({required this.holeRect, required this.pulseValue});

  @override
  void paint(Canvas canvas, Size size) {
    final fullPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));

    if (holeRect != null) {
      final rrect =
          RRect.fromRectAndRadius(holeRect!, const Radius.circular(18));
      final holePath = Path()..addRRect(rrect);
      final combined =
          Path.combine(PathOperation.difference, fullPath, holePath);

      canvas.drawPath(
        combined,
        Paint()..color = const Color(0xFF0F172A).withValues(alpha: 0.78),
      );

      final glowPaint = Paint()
        ..color =
            const Color(0xFFF59E0B).withValues(alpha: 0.45 + (pulseValue * 0.55))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 + (pulseValue * 1.5);
      canvas.drawRRect(rrect, glowPaint);
    } else {
      canvas.drawPath(
        fullPath,
        Paint()..color = const Color(0xFF0F172A).withValues(alpha: 0.78),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpotlightPainter oldDelegate) {
    return oldDelegate.holeRect != holeRect ||
        oldDelegate.pulseValue != pulseValue;
  }
}