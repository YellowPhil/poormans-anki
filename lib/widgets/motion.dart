import 'package:flutter/material.dart';

extension MotionContext on BuildContext {
  bool get reducedMotion => MediaQuery.maybeDisableAnimationsOf(this) ?? false;

  /// Zero when the platform asks for reduced motion.
  Duration motion(int milliseconds) =>
      reducedMotion ? Duration.zero : Duration(milliseconds: milliseconds);
}

/// Fades in while rising 6px over 180ms, once, on mount.
class RiseIn extends StatefulWidget {
  const RiseIn({super.key, required this.child});

  final Widget child;

  static const duration = Duration(milliseconds: 180);

  @override
  State<RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<RiseIn> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: RiseIn.duration,
  );
  late final Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    if (context.reducedMotion) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _progress,
    builder: (_, child) => Opacity(
      opacity: _progress.value,
      child: Transform.translate(
        offset: Offset(0, 6 * (1 - _progress.value)),
        child: child,
      ),
    ),
    child: widget.child,
  );
}
