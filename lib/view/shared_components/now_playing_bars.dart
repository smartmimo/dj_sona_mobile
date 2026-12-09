import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

class NowPlayingBars extends StatefulWidget {
  const NowPlayingBars({
    super.key,
    required this.isPlaying,
    this.color,
    this.size = 20,
  });

  final bool isPlaying;
  final Color? color;
  final double size;

  @override
  State<NowPlayingBars> createState() => _NowPlayingBarsState();
}

class _NowPlayingBarsState extends State<NowPlayingBars> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    if (widget.isPlaying) _controller.repeat();
  }

  @override
  void didUpdateWidget(NowPlayingBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying == oldWidget.isPlaying) return;
    widget.isPlaying ? _controller.repeat() : _controller.stop(); // freezes in place when paused
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(painter: _BarsPainter(_controller, color)),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.animation, this.color) : super(repaint: animation);

  final Animation<double> animation;
  final Color color;

  // Integer frequencies keep the loop seamless; phases make the bars look independent.
  static const _frequencies = [1, 2, 1];
  static const _phases = [0.0, 1.7, 3.1];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final count = _frequencies.length;
    final gap = size.width * 0.12;
    final barWidth = (size.width - gap * (count - 1)) / count;

    for (var i = 0; i < count; i++) {
      final wave = math.sin(2 * math.pi * animation.value * _frequencies[i] + _phases[i]);
      final heightFactor = 0.25 + 0.75 * (0.5 + 0.5 * wave); // 25%..100%
      final h = size.height * heightFactor;
      final left = i * (barWidth + gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, size.height - h, barWidth, h),
          Radius.circular(barWidth / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.color != color;
}
