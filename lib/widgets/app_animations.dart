import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class SmoothPageTransitionsBuilder extends PageTransitionsBuilder {
  const SmoothPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutQuart,
      reverseCurve: Curves.easeInCubic,
    );

    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0.05, 0.0),
        end: Offset.zero,
      ).animate(curved),
      child: FadeTransition(
        opacity: Tween<double>(begin: 0.0, end: 1.0).animate(curved),
        child: child,
      ),
    );
  }
}

/// Latar belakang gradasi lembut yang bergerak perlahan di GPU
class AnimatedAmbientBackground extends StatefulWidget {
  final Widget child;
  const AnimatedAmbientBackground({super.key, required this.child});

  @override
  State<AnimatedAmbientBackground> createState() =>
      _AnimatedAmbientBackgroundState();
}

class _AnimatedAmbientBackgroundState extends State<AnimatedAmbientBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) {
          final t = Curves.easeInOutSine.transform(_ctrl.value);
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.lerp(
                    Alignment.topLeft, Alignment.topRight, t)!,
                end: Alignment.lerp(
                    Alignment.bottomRight, Alignment.bottomLeft, t)!,
                colors: const [
                  Color(0xFFF4F6FB),
                  Color(0xFFE8EEFF),
                  Color(0xFFF1F5F9),
                ],
              ),
            ),
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// Kotak dengan animasi gradasi mengalir untuk Header & Hero Card
class AnimatedGradientBox extends StatefulWidget {
  final List<Color> colors;
  final BorderRadius? borderRadius;
  final List<BoxShadow>? boxShadow;
  final Duration duration;
  final Widget child;

  const AnimatedGradientBox({
    super.key,
    required this.colors,
    this.borderRadius,
    this.boxShadow,
    this.duration = const Duration(seconds: 5),
    required this.child,
  });

  @override
  State<AnimatedGradientBox> createState() => _AnimatedGradientBoxState();
}

class _AnimatedGradientBoxState extends State<AnimatedGradientBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) {
          final t = Curves.easeInOutSine.transform(_ctrl.value);
          return Container(
            decoration: BoxDecoration(
              borderRadius: widget.borderRadius,
              boxShadow: widget.boxShadow,
              gradient: LinearGradient(
                begin: Alignment.lerp(
                    Alignment.topLeft, const Alignment(0.3, -1.0), t)!,
                end: Alignment.lerp(
                    Alignment.bottomRight, const Alignment(-0.3, 1.0), t)!,
                colors: widget.colors,
              ),
            ),
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// Transisi antar-tab geser horizontal mulus sekaligus menjaga posisi scroll
class SmoothTabSwitcher extends StatefulWidget {
  final int currentIndex;
  final List<Widget> children;
  final Duration duration;

  const SmoothTabSwitcher({
    super.key,
    required this.currentIndex,
    required this.children,
    this.duration = const Duration(milliseconds: 220),
  });

  @override
  State<SmoothTabSwitcher> createState() => _SmoothTabSwitcherState();
}

class _SmoothTabSwitcherState extends State<SmoothTabSwitcher> {
  int _prevIndex = 0;

  @override
  void didUpdateWidget(covariant SmoothTabSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      _prevIndex = oldWidget.currentIndex;
    }
  }

  @override
  Widget build(BuildContext context) {
    final arah = widget.currentIndex >= _prevIndex ? 1.0 : -1.0;

    return Stack(
      fit: StackFit.expand,
      children: List.generate(widget.children.length, (index) {
        final aktif = index == widget.currentIndex;
        final offsetGeser = index < widget.currentIndex
            ? Offset(-0.035 * arah.abs(), 0)
            : Offset(0.035 * arah.abs(), 0);

        return IgnorePointer(
          ignoring: !aktif,
          child: AnimatedOpacity(
            duration: widget.duration,
            curve: Curves.easeOutCubic,
            opacity: aktif ? 1.0 : 0.0,
            child: AnimatedSlide(
              duration: widget.duration,
              curve: Curves.easeOutQuart,
              offset: aktif ? Offset.zero : offsetGeser,
              child: TickerMode(
                enabled: aktif,
                child: widget.children[index],
              ),
            ),
          ),
        );
      }),
    );
  }
}

class SmoothBottomNav extends StatelessWidget {
  final int selectedIndex;
  final List<NavigationDestination> destinations;
  final ValueChanged<int> onDestinationSelected;
  final Color activeColor;
  final Color inactiveColor;

  const SmoothBottomNav({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onDestinationSelected,
    this.activeColor = const Color(0xFF1E3A8A),
    this.inactiveColor = const Color(0xFF64748B),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: List.generate(destinations.length, (idx) {
              final dest = destinations[idx];
              final aktif = idx == selectedIndex;

              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (idx != selectedIndex) {
                      HapticFeedback.selectionClick();
                      onDestinationSelected(idx);
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(
                      vertical: 7,
                      horizontal: 4,
                    ),
                    decoration: BoxDecoration(
                      color: aktif
                          ? activeColor.withValues(alpha: 0.11)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedScale(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutBack,
                          scale: aktif ? 1.12 : 1.0,
                          child: IconTheme.merge(
                            data: IconThemeData(
                              size: 22,
                              color: aktif ? activeColor : inactiveColor,
                            ),
                            child: aktif
                                ? (dest.selectedIcon ?? dest.icon)
                                : dest.icon,
                          ),
                        ),
                        const SizedBox(height: 3),
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 180),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight:
                                aktif ? FontWeight.w800 : FontWeight.w500,
                            color: aktif ? activeColor : inactiveColor,
                          ),
                          child: Text(
                            dest.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}