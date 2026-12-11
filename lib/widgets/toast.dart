import 'package:flutter/material.dart';

import '../theme/design_tokens.dart';
import 'key_cap.dart';
import 'motion.dart';
import 'pressable.dart';

/// Status line with an optional Undo, rising in on mount.
class Toast extends StatelessWidget {
  const Toast({
    super.key,
    required this.message,
    this.onUndo,
    this.undoKey = 'Z',
    this.width = 360,
  });

  final String message;
  final VoidCallback? onUndo;

  /// Null hides the key cap (touch layouts).
  final String? undoKey;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return RiseIn(
      child: Semantics(
        liveRegion: true,
        child: Container(
          width: width,
          constraints: const BoxConstraints(minHeight: 44),
          padding: EdgeInsets.fromLTRB(16, 0, onUndo == null ? 16 : 6, 0),
          decoration: BoxDecoration(
            color: t.raised,
            borderRadius: t.corners(10),
            border: Border.all(color: t.borderStrong),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(fontSize: 13, color: t.text),
                ),
              ),
              if (onUndo != null)
                Pressable(
                  key: const Key('toast-undo'),
                  onTap: onUndo,
                  builder: (context, state) => AnimatedContainer(
                    duration: context.motion(120),
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: state.hovered ? t.hover : Colors.transparent,
                      borderRadius: t.corners(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Undo',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: t.text,
                          ),
                        ),
                        if (undoKey != null) ...[
                          const SizedBox(width: 8),
                          KeyCap(undoKey!),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
