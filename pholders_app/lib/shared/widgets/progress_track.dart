import 'package:flutter/material.dart';

/// One step on a [ProgressTrack].
class TrackStep {
  const TrackStep({
    required this.id,
    required this.label,
    required this.colour,
    this.count,
    this.apart = false,
    this.done = false,
  });

  /// Names the step's keys: `<prefix>-tab-<id>` and `<prefix>-count-<id>`.
  final String id;
  final String label;

  /// The dot's colour, the same as the status's elsewhere.
  final Color colour;

  /// How many are at this step; null while they are loading, or when the
  /// track shows one item's progress rather than counts.
  final int? count;

  /// Passed already, on a track showing one item's progress: ticked.
  final bool done;

  /// Not a step on the way, such as cancelled, which can stop anything at
  /// any step: the line does not run into it.
  final bool apart;
}

/// The steps a list's items move through, each with how many are at it.
/// Picking one opens the items at that step.
///
/// With [onSelect] null it shows one item's progress instead: the steps it
/// has passed ticked, the one it is at ([selected]) dark, and no counts.
///
/// On a wide screen it runs down the left in a white card with the teal
/// edge, a dot on a line for each step; on a narrow one ([across]) it runs
/// across the top as a row of pills.
class ProgressTrack extends StatelessWidget {
  const ProgressTrack({
    super.key,
    required this.steps,
    required this.selected,
    required this.onSelect,
    required this.keyPrefix,
    this.across = false,
    this.title,
  });

  final List<TrackStep> steps;
  final String selected;
  final ValueChanged<String>? onSelect;
  final String keyPrefix;
  final bool across;

  /// A heading over the steps, such as "Order progress".
  final String? title;

  bool get _progress => onSelect == null;

  static const Color _teal = Color(0xFF309CA3);
  static const Color _aqua = Color(0xFF6DD0D8);
  static const Color _textDark = Color(0xFF1F2937);
  static const Color _textMuted = Color(0xFF6B7280);
  static const Color _line = Color(0xFFD1D5DB);

  @override
  Widget build(BuildContext context) => across ? _across() : _down();

  Widget _down() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(25),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(left: BorderSide(color: _aqua, width: 11)),
        ),
        child: ListView(
          key: ValueKey('$keyPrefix-track'),
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                child: Text(
                  title!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _textMuted,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            for (var i = 0; i < steps.length; i++) _step(i),
          ],
        ),
      ),
    );
  }

  Widget _step(int i) {
    final step = steps[i];
    final chosen = step.id == selected;
    final lineAbove = i > 0 && !step.apart;
    final lineBelow = i < steps.length - 1 && !steps[i + 1].apart;
    return InkWell(
      key: ValueKey('$keyPrefix-tab-${step.id}'),
      onTap: onSelect == null ? null : () => onSelect!(step.id),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: 46,
        margin: EdgeInsets.only(top: step.apart && i > 0 ? 12 : 0),
        padding: const EdgeInsets.only(right: 10),
        decoration: BoxDecoration(
          color: chosen ? Colors.black : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 32,
              child: Column(
                children: [
                  Expanded(
                    child: Container(
                        width: 2, color: lineAbove ? _line : null),
                  ),
                  if (step.done)
                    Container(
                      width: 16,
                      height: 16,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: _teal,
                      ),
                      child: const Icon(Icons.check,
                          size: 11, color: Colors.white),
                    )
                  else
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        // On one item's progress, steps still to come are
                        // pale; only the one it is at has its colour.
                        color: _progress && !chosen ? _line : step.colour,
                        border: Border.all(
                            color: chosen ? Colors.white : Colors.transparent,
                            width: 2),
                      ),
                    ),
                  Expanded(
                    child: Container(
                        width: 2, color: lineBelow ? _line : null),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Text(
                step.label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: chosen
                      ? Colors.white
                      : _progress && !step.done
                          ? _textMuted
                          : _textDark,
                ),
              ),
            ),
            if (!_progress)
              Text(
                step.count == null ? '–' : '${step.count}',
                key: ValueKey('$keyPrefix-count-${step.id}'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: chosen ? Colors.white : _textMuted,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _across() {
    return SingleChildScrollView(
      key: ValueKey('$keyPrefix-track'),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final step in steps)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: InkWell(
                key: ValueKey('$keyPrefix-tab-${step.id}'),
                onTap: onSelect == null ? null : () => onSelect!(step.id),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: step.id == selected
                        ? Colors.black
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    step.count == null || _progress
                        ? '${step.done ? '✓ ' : ''}${step.label}'
                        : '${step.label} ${step.count}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color:
                          step.id == selected ? Colors.white : _textMuted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The teal the track uses for "All".
  static const Color allColour = _teal;
}
