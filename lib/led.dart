import 'package:flutter/material.dart';

import 'theme.dart';

/// Time to the next bus with a line under it. A new value rolls into place.
class ArrivalTime extends StatelessWidget {
  const ArrivalTime(this.minutes, {super.key, this.caption});

  /// null when nothing is known, 0 when the bus is due.
  final int? minutes;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final m = minutes;
    final text = m == null ? '—' : (m <= 0 ? 'Due' : '$m min');
    final colors = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 56),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            ClipRect(
              child: AnimatedSwitcher(
                duration: motion(context, 350),
                switchInCurve: ease,
                transitionBuilder: (child, a) => SlideTransition(
                  position: Tween(begin: const Offset(0, 1), end: Offset.zero)
                      .animate(a),
                  child: child,
                ),
                child: Text(text,
                    key: ValueKey(text),
                    style: heading(20, accent(context))),
              ),
            ),
            if (caption != null) ...[
              const SizedBox(height: 4),
              Text(caption!,
                  style: TextStyle(
                      fontSize: 12, color: colors.onSurfaceVariant)),
            ],
          ]),
    );
  }
}
