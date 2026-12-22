import 'package:flutter/material.dart';

import 'press.dart';
import 'theme.dart';

/// The design's floating round button.
class RoundButton extends StatelessWidget {
  const RoundButton(
      {super.key,
      required this.icon,
      required this.tooltip,
      required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Press(
        onTap: onPressed,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            shape: BoxShape.circle,
            boxShadow: const [
              BoxShadow(
                  color: Color(0x2910201A),
                  blurRadius: 20,
                  offset: Offset(0, 6)),
            ],
          ),
          child: Icon(icon, size: 20, color: accent(context)),
        ),
      ),
    );
  }
}

/// Bottom bar of an inner screen: back under the left thumb, actions right.
class ReachBar extends StatelessWidget {
  const ReachBar({super.key, this.action});

  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 12),
        child: Row(children: [
          RoundButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Back',
              onPressed: () => Navigator.maybePop(context)),
          const Spacer(),
          if (action != null) action!,
        ]),
      ),
    );
  }
}
