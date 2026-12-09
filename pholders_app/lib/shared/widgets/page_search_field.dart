import 'package:flutter/material.dart';

/// Whether every word of [query] appears somewhere in [fields], case
/// ignored. An empty query matches everything.
bool matchesSearch(String query, Iterable<String?> fields) {
  final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return true;
  final haystack = fields.whereType<String>().join(' ').toLowerCase();
  return words.every(haystack.contains);
}

/// A page's own search box, in its header: it searches what that page
/// shows, on the step or tab that is open. It replaces the top bar's box,
/// which was drawn as text and searched nothing.
class PageSearchField extends StatefulWidget {
  const PageSearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.width = 280,
  });

  final String hint;
  final ValueChanged<String> onChanged;

  /// Null to fill the width it is given, as on a phone.
  final double? width;

  @override
  State<PageSearchField> createState() => _PageSearchFieldState();
}

class _PageSearchFieldState extends State<PageSearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: 40,
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _controller,
        builder: (context, value, _) => TextField(
          controller: _controller,
          onChanged: widget.onChanged,
          style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle:
                const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
            prefixIcon:
                const Icon(Icons.search, size: 18, color: Color(0xFF1F2937)),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () {
                      _controller.clear();
                      widget.onChanged('');
                    },
                  ),
            filled: true,
            fillColor: Colors.white,
            contentPadding: EdgeInsets.zero,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: const BorderSide(color: Color(0xFF6DD0D8)),
            ),
          ),
        ),
      ),
    );
  }
}
