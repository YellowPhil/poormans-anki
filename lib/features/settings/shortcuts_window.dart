import 'package:flutter/material.dart';

import '../../widgets/chrome.dart';
import '../../widgets/key_cap.dart';

Future<void> showShortcutsWindow(BuildContext context) =>
    showWindow<void>(context, (_) => const ShortcutsWindow());

typedef _Shortcut = (String action, List<String> keys);

const _groups = <(String, List<_Shortcut>)>[
  (
    'Anywhere',
    [
      ('Search', ['⌘K']),
      ('New card', ['N']),
      ('Start review', ['R']),
      ('Go to Today', ['G', 'T']),
      ('Go to Statistics', ['G', 'S']),
      ('Today, Statistics, decks', ['⌘1', '⌘2', '⌘3']),
      ('This list', ['?']),
    ],
  ),
  (
    'Review',
    [
      ('Next side', ['SPACE']),
      ('Rate', ['1', '2', '3', '4']),
      ('Undo', ['Z']),
      ('Edit card', ['E']),
      ('End session', ['ESC']),
    ],
  ),
  (
    'Deck',
    [
      ('Move', ['↑', '↓']),
      ('Open card', ['↵']),
      ('Remove card', ['⌫']),
    ],
  ),
  (
    'Editor',
    [
      ('Next side', ['TAB']),
      ('Save', ['⌘↵']),
      ('Close', ['ESC']),
    ],
  ),
];

class ShortcutsWindow extends StatelessWidget {
  const ShortcutsWindow({super.key});

  @override
  Widget build(BuildContext context) => WindowPanel(
    title: 'Keyboard shortcuts',
    width: 720,
    child: Material(
      type: MaterialType.transparency,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Wrap(
          spacing: 40,
          runSpacing: 24,
          children: [
            for (final (label, shortcuts) in _groups)
              SizedBox(
                width: 300,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionLabel(
                      label,
                      padding: const EdgeInsets.only(bottom: 6),
                    ),
                    for (final (action, keys) in shortcuts)
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 34),
                        child: Row(
                          children: [
                            Expanded(child: Text(action)),
                            for (final key in keys) ...[
                              const SizedBox(width: 6),
                              KeyCap(key),
                            ],
                          ],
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
