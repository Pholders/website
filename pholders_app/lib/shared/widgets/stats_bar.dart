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

/// The dashboard's totals: one white card on the teal edge, the figures side
/// by side with a thin line between, each with its icon in a pale pill, its
/// label, the figure in bold and a short line under it.
///
/// Keys: [keyPrefix]-stat-<label> on each figure's column and
/// [keyPrefix]-value-<label> on its value.
class StatsBar extends StatelessWidget {
  const StatsBar({super.key, required this.items, required this.keyPrefix});

  final List<StatItem> items;
  final String keyPrefix;

  static const Color _aqua = Color(0xFF6DD0D8);

  /// An icon drawn as the dashboard draws its.
  static Widget icon(IconData data) =>
      Icon(data, size: 16, color: Colors.black);

  /// One of the app's own icons.
  static Widget asset(String path) =>
      Image.asset(path, width: 18, height: 18);

  @override
  Widget build(BuildContext context) {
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
                  padding:
                      const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                  child: Row(
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0)
                          Container(
                            width: 1,
                            color: const Color(0xFFE5E7EB),
                            margin: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                        Expanded(child: _stat(items[i])),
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

  Widget _stat(StatItem item) {
    return Column(
      key: ValueKey('$keyPrefix-stat-${item.label}'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 32,
          height: 28,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: const Color(0x33309CA3),
            borderRadius: BorderRadius.circular(100),
          ),
          child: item.icon,
        ),
        const SizedBox(height: 6),
        Text(
          item.label,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 9, color: Colors.black, fontFamily: 'Sora'),
        ),
        const SizedBox(height: 4),
        // A long figure (a medicine's name, a large sum) shrinks to fit
        // rather than spilling into its neighbour.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            item.value,
            key: ValueKey('$keyPrefix-value-${item.label}'),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: Colors.black,
              fontFamily: 'Sora',
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          item.subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 7, color: Color(0x66000000), fontFamily: 'Sora'),
        ),
      ],
    );
  }
}
