import 'package:flutter/material.dart';

/// One figure on a [StatsBar].
class StatItem {
  const StatItem({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
  });

  final String label;
  final String value;

  /// A short line on what the figure means.
  final String subtitle;

  /// The icon over the figure: [Icon] or an [Image] of the app's own.
  final Widget icon;
}

/// A page's totals in the dashboard's style: one white card on the teal
/// edge, the figures side by side with a thin line between, each with its
/// icon in a pale circle, its label, the figure large and light, and a short
/// line under it. On a phone, four or more go two to a row.
///
/// Keys: [keyPrefix]-stat-<label> on each figure's column and
/// [keyPrefix]-value-<label> on its value.
class StatsBar extends StatelessWidget {
  const StatsBar({super.key, required this.items, required this.keyPrefix});

  final List<StatItem> items;
  final String keyPrefix;

  static const Color _aqua = Color(0xFF6DD0D8);
  static const Color _line = Color(0xFFE5E7EB);
  static const Color _muted = Color(0xFF7C8B8D);

  /// An icon drawn as the dashboard draws its.
  static Widget icon(IconData data) =>
      Icon(data, size: 20, color: Colors.black);

  /// One of the app's own icons.
  static Widget asset(String path) =>
      Image.asset(path, width: 20, height: 20);

  @override
  Widget build(BuildContext context) {
    // Decided outside the card, which sizes itself to what it holds.
    return LayoutBuilder(builder: (context, constraints) {
      final perRow =
          constraints.maxWidth < 560 && items.length > 3 ? 2 : items.length;
      final rows = [
        for (var i = 0; i < items.length; i += perRow)
          items.sublist(i, (i + perRow).clamp(0, items.length)),
      ];
      return ClipRRect(
        borderRadius: BorderRadius.circular(25),
        child: Container(
          color: Colors.white,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 11, color: _aqua),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        vertical: 14, horizontal: 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var r = 0; r < rows.length; r++) ...[
                          if (r > 0) const Divider(height: 20, color: _line),
                          _row(rows[r], perRow),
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
    });
  }

  Widget _row(List<StatItem> row, int perRow) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < perRow; i++) ...[
            if (i > 0)
              Container(
                width: 1,
                color: i < row.length ? _line : Colors.transparent,
                margin: const EdgeInsets.symmetric(horizontal: 8),
              ),
            Expanded(
                child: i < row.length ? _stat(row[i]) : const SizedBox()),
          ],
        ],
      ),
    );
  }

  Widget _stat(StatItem item) {
    return Column(
      key: ValueKey('$keyPrefix-stat-${item.label}'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(9),
          decoration: const BoxDecoration(
            color: Color(0xFFE0F4F5),
            shape: BoxShape.circle,
          ),
          child: item.icon,
        ),
        const SizedBox(height: 8),
        Text(
          item.label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: Colors.black),
        ),
        const SizedBox(height: 2),
        // A long figure (a medicine's name, a large sum) shrinks to fit
        // rather than spilling into its neighbour.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            item.value,
            key: ValueKey('$keyPrefix-value-${item.label}'),
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w400,
              color: Colors.black,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          item.subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11, color: _muted),
        ),
      ],
    );
  }
}
