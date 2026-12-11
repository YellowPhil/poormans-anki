import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// Scrolling 728px reading column shared by the desktop Today, Statistics
/// and Study plan pages.
class PageColumn extends StatelessWidget {
  const PageColumn({super.key, required this.children, this.compact = false});

  final List<Widget> children;
  final bool compact;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: compact
        ? const EdgeInsets.fromLTRB(20, 26, 20, 24)
        : const EdgeInsets.fromLTRB(24, 56, 24, 64),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

class Headline extends StatelessWidget {
  const Headline({
    super.key,
    required this.title,
    this.subtitle,
    this.compact = false,
  });

  final String title;
  final String? subtitle;

  /// Phones use the larger 32px title.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: TextStyle(
              fontSize: compact ? 32 : 26,
              fontWeight: FontWeight.w500,
              letterSpacing: t.tracking(compact ? -0.7 : -0.4),
              height: compact ? 1.2 : 1.3,
              color: t.text,
            ),
          ),
        ),
        if (subtitle != null)
          Padding(
            padding: EdgeInsets.only(top: compact ? 8 : 10),
            child: Text(
              subtitle!,
              style: TextStyle(fontSize: 14, color: t.muted),
            ),
          ),
      ],
    );
  }
}

/// Section heading with an optional right-aligned caption.
class SectionHeading extends StatelessWidget {
  const SectionHeading(
    this.label, {
    super.key,
    this.caption,
    this.top = 40,
    this.bottom = 12,
  });

  final String label;
  final Widget? caption;
  final double top;
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top, bottom: bottom),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(label, style: context.tokens.label),
          ),
        ),
        ?caption,
      ],
    ),
  );
}

/// `■ at the daily budget of 50`.
class BudgetLegend extends StatelessWidget {
  const BudgetLegend({super.key, required this.budget});

  final int budget;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '■ ',
            style: TextStyle(color: t.bar),
          ),
          TextSpan(text: 'at the daily budget of $budget'),
        ],
      ),
      style: TextStyle(fontSize: 12, color: t.muted),
    );
  }
}

class TableColumn {
  const TableColumn(this.label, {this.flex = 1, this.numeric = false});

  final String label;
  final int flex;
  final bool numeric;
}

/// Header plus 44px rows separated by hairlines; the first cell of a row
/// is its heading, [strongColumn] is drawn in the text colour.
class PlainTable extends StatelessWidget {
  const PlainTable({
    super.key,
    required this.columns,
    required this.rows,
    this.strongColumn,
    this.minWidth = 440,
  });

  final List<TableColumn> columns;
  final List<List<String>> rows;
  final int? strongColumn;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget cell(int index, Widget child) => Expanded(
      flex: columns[index].flex,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Align(
          alignment: columns[index].numeric
              ? Alignment.centerRight
              : Alignment.centerLeft,
          child: child,
        ),
      ),
    );
    final header = Container(
      height: 36,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          for (final (i, c) in columns.indexed)
            cell(i, Text(c.label, style: t.label)),
        ],
      ),
    );
    final body = [
      for (final (r, row) in rows.indexed)
        Container(
          height: 44,
          decoration: BoxDecoration(
            border: r == rows.length - 1
                ? null
                : Border(bottom: BorderSide(color: t.border)),
          ),
          child: Row(
            children: [
              for (final (i, value) in row.indexed)
                cell(
                  i,
                  Text(
                    value,
                    overflow: TextOverflow.ellipsis,
                    style: i == 0
                        ? TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: t.text,
                          )
                        : TextStyle(
                            fontSize: 14,
                            color: i == strongColumn ? t.text : t.muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                  ),
                ),
            ],
          ),
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final table = Column(children: [header, ...body]);
        if (constraints.maxWidth >= minWidth) return table;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: minWidth, child: table),
        );
      },
    );
  }
}
