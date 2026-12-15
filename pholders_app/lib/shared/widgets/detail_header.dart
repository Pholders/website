import 'package:flutter/material.dart';

/// The page heading while one item is open in place of a list: the way
/// back, whose it is by name, and share, print and call.
class DetailHeader extends StatelessWidget {
  const DetailHeader({
    super.key,
    required this.title,
    required this.onBack,
    this.titleKey,
    this.actions,
    this.titleStyle,
  });

  /// The patient's name, or empty while it is still loading.
  final String title;
  final VoidCallback onBack;
  final Key? titleKey;

  /// The buttons at the right. Left out, share, print and call.
  final List<Widget>? actions;

  /// The name's style; left out, the bold heading the doctor's pages use.
  final TextStyle? titleStyle;

  static const Color _teal = Color(0xFF309CA3);
  static const Color _bgLight = Color(0x33309CA3);
  static const Color _textDark = Color(0xFF1F2937);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        InkWell(
          key: const ValueKey('detail-back'),
          onTap: onBack,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: _bgLight,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.arrow_back, size: 18, color: _teal),
          ),
        ),
        const SizedBox(width: 12),
        // The name gives way on a narrow screen, the buttons do not.
        Expanded(
          child: Text(
            title,
            key: titleKey,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: titleStyle ??
                const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: _textDark,
                ),
          ),
        ),
        for (final action in actions ??
            const [
              _IconBtn(assetPath: 'assets/share-icon.png', tooltip: 'Share'),
              _IconBtn(assetPath: 'assets/printer-icon.png', tooltip: 'Print'),
              _IconBtn(assetPath: 'assets/call-icon.png', tooltip: 'Call'),
            ]) ...[
          const SizedBox(width: 8),
          action,
        ],
      ],
    );
  }
}

class _IconBtn extends StatelessWidget {
  const _IconBtn({required this.assetPath, required this.tooltip});
  final String assetPath;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: DetailHeader._bgLight,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Image.asset(assetPath, width: 16, height: 16),
        ),
      ),
    );
  }
}
