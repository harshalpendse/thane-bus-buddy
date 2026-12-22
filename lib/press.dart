import 'package:flutter/material.dart';

import 'theme.dart';

/// Shrinks and fades a little while held.
class Press extends StatefulWidget {
  const Press({super.key, required this.child, required this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;

  void _set(bool down) {
    if (mounted) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final time = motion(context, 250);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? 0.96 : 1,
          duration: time,
          curve: ease,
          child: AnimatedOpacity(
            opacity: _down ? 0.7 : 1,
            duration: time,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
