import 'package:flutter/material.dart';

/// A script number short enough to read in a list: "RX-…77E77B00" for the
/// long generated ones, whose end is the part that tells them apart. Short
/// numbers are shown whole.
String shortScriptNumber(String number) {
  if (number.length <= 14) return number;
  final dash = number.indexOf('-');
  final prefix = dash > 0 && dash <= 4 ? number.substring(0, dash + 1) : '';
  return '$prefix…${number.substring(number.length - 8)}';
}

/// A script number in a table or card: shortened by [shortScriptNumber], with
/// the whole number on hover and long-press, and selectable there to copy.
class ScriptNumberText extends StatelessWidget {
  const ScriptNumberText(
    this.number, {
    super.key,
    this.style,
    this.prefix = '',
  });

  final String number;
  final TextStyle? style;

  /// Text before the number, such as "#3 · ".
  final String prefix;

  @override
  Widget build(BuildContext context) {
    final short = shortScriptNumber(number);
    final text = Text(
      '$prefix$short',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    if (short == number) return text;
    return Tooltip(message: number, child: text);
  }
}
