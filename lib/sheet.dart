// The bottom sheet from the design: stops at three heights, follows the finger
// and settles by release speed. It can be caught mid-flight.
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

enum Detent { peek, half, full }

class StopSheet extends StatefulWidget {
  const StopSheet(
      {super.key,
      required this.header,
      required this.body,
      required this.above});

  final Widget header;

  /// Gets true when the sheet is fully open, so its list may scroll.
  final Widget Function(bool full) body;

  /// Floats just over the sheet and fades once it passes half height.
  final Widget above;

  @override
  State<StopSheet> createState() => StopSheetState();
}

class StopSheetState extends State<StopSheet>
    with SingleTickerProviderStateMixin {
  // The value is the visible height in pixels.
  late final _height = AnimationController.unbounded(vsync: this, value: 140);
  Detent _detent = Detent.peek;
  double _raw = 140;
  double _full = 716;

  static const _peek = 140.0;

  double _of(Detent d) => switch (d) {
        Detent.peek => _peek,
        Detent.half => _full < 420 ? _full : 420,
        Detent.full => _full,
      };

  @override
  void dispose() {
    _height.dispose();
    super.dispose();
  }

  void snapTo(Detent detent, [double velocity = 0]) {
    if (detent != _detent) {
      HapticFeedback.selectionClick();
      if (detent != Detent.full) FocusScope.of(context).unfocus();
    }
    setState(() => _detent = detent);
    final target = _of(detent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _height.value = target;
      return;
    }
    _height.animateWith(SpringSimulation(
      // Critically damped: no bounce, settles in about half a second.
      SpringDescription.withDampingRatio(mass: 1, stiffness: 200, ratio: 1),
      _height.value,
      target,
      velocity,
    ));
  }

  void _release(double velocity) {
    // Where the sheet would be a fifth of a second from now.
    final aim = _height.value + velocity * 0.2;
    var best = Detent.peek;
    for (final d in Detent.values) {
      if ((_of(d) - aim).abs() < (_of(best) - aim).abs()) best = d;
    }
    snapTo(best, velocity);
  }

  void _drag(double delta) {
    _raw -= delta;
    // Past either end it gives way at a fifth of the finger's speed.
    _height.value = _raw > _full
        ? _full + (_raw - _full) * 0.2
        : _raw < _peek
            ? _peek - (_peek - _raw) * 0.2
            : _raw;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final top = MediaQuery.paddingOf(context).top;
    return LayoutBuilder(builder: (context, box) {
      final full = box.maxHeight - (top + 8 > 56 ? top + 8 : 56);
      final resized = (full - _full).abs() > 0.5;
      _full = full < _peek + 1 ? _peek + 1 : full;
      if (resized && _detent != Detent.peek && !_height.isAnimating) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _height.value = _of(_detent);
        });
      }
      final sheet = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragDown: (_) {
          _height.stop();
          _raw = _height.value;
        },
        onVerticalDragUpdate: (d) => _drag(d.primaryDelta ?? 0),
        onVerticalDragEnd: (d) => _release(-(d.primaryVelocity ?? 0)),
        // A tap cancels the drag too; leave a snap it started alone.
        onVerticalDragCancel: () {
          if (!_height.isAnimating) _release(0);
        },
        child: Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x1F10201A),
                  blurRadius: 24,
                  offset: Offset(0, -6)),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: gutter),
          child: Material(
            type: MaterialType.transparency,
            child: Column(children: [
              Semantics(
                button: true,
                label: 'Resize stop list',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => snapTo(
                      Detent.values[(_detent.index + 1) % Detent.values.length]),
                  child: SizedBox(
                    height: 20,
                    width: double.infinity,
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 5,
                        decoration: BoxDecoration(
                            color: colors.outline,
                            borderRadius: BorderRadius.circular(3)),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: 48, child: widget.header),
              Expanded(child: widget.body(_detent == Detent.full)),
            ]),
          ),
        ),
      );
      return AnimatedBuilder(
        animation: _height,
        child: RepaintBoundary(child: sheet),
        builder: (context, child) {
          final v = _height.value;
          final half = _of(Detent.half);
          final hidden = v > half + 40;
          return Stack(children: [
            Positioned(
              right: gutter,
              bottom: (v < half ? v : half) + 12,
              child: IgnorePointer(
                ignoring: hidden,
                child: AnimatedOpacity(
                  opacity: hidden ? 0 : 1,
                  duration: motion(context, 300),
                  child: widget.above,
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              height: _full,
              bottom: v - _full,
              child: child!,
            ),
          ]);
        },
      );
    });
  }
}
