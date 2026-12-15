import 'package:flutter/material.dart';

/// Visual only: the surrounding button supplies the accessible tooltip.
class V370WebBellBadge extends StatelessWidget {
  const V370WebBellBadge({
    super.key,
    required this.unread,
    required this.child,
  });

  final int unread;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: 32,
      height: 30,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          child,
          if (unread > 0)
            Positioned(
              top: 0,
              right: -3,
              child: ExcludeSemantics(
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 16,
                    minHeight: 16,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.error,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.surface, width: 1),
                  ),
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: colors.onError,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
