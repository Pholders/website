import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:redux/redux.dart';

import '../../../../app/app_state.dart';
import '../../../../shared/theme/app_theme.dart';
import '../../../../shared/utils/responsive_helper.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../data/models/appointment.dart';
import '../redux/appointments_actions.dart';
import '../../../../shared/widgets/logo_loader.dart';

/// Doctor Appointments page matching Figma "List of appointments".
class AppointmentsPage extends StatefulWidget {
  const AppointmentsPage({super.key});

  @override
  State<AppointmentsPage> createState() => _AppointmentsPageState();
}

class _AppointmentsPageState extends State<AppointmentsPage> {
  int _selectedTab = 0;

  /// Opens on the month: on a single day, Past visits is usually empty.
  String _viewMode = 'Month';

  /// The day the period is built around; the arrows and the date chip move it.
  DateTime _anchor = DateUtils.dateOnly(DateTime.now());

  DateTimeRange get _period => periodFor(_viewMode, _anchor);

  final _searchController = TextEditingController();
  String _query = '';

  /// Searching looks across every date; otherwise only the period shows.
  bool _inScope(Appointment a) =>
      _query.trim().isEmpty ? a.isWithin(_period) : appointmentMatches(a, _query);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _step(int direction) =>
      setState(() => _anchor = stepAnchor(_viewMode, _anchor, direction));

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _anchor,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _anchor = DateUtils.dateOnly(picked));
    }
  }

  @override
  void initState() {
    super.initState();
    // Dispatch after the first frame so the store is available via context.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        StoreProvider.of<AppState>(context)
            .dispatch(const LoadAppointmentsAction());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // As the patients page: white round the edge, the pale rounded panel
    // filling the rest. On a phone the title sits over the search and the
    // page scrolls as a whole.
    final compact = ResponsiveHelper.isMobile(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Appointments',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: compact ? 24 : 30, color: Colors.black),
        ),
        const SizedBox(height: 6),
        Text(
          'Stay organized and on track with your calendar',
          style: TextStyle(fontSize: compact ? 15 : 18, color: _muted),
        ),
      ],
    );
    final search = _SearchField(
      controller: _searchController,
      hint: 'Search by patient, reason or status',
      onChanged: (value) => setState(() => _query = value),
      width: compact ? double.infinity : 300,
    );
    return Scaffold(
      backgroundColor: Colors.white,
      body: Padding(
        padding: ResponsiveHelper.pageMargin(context),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: _panelBg,
            borderRadius: BorderRadius.circular(compact ? 20 : 32),
          ),
          padding: ResponsiveHelper.panelPadding(context),
          child: ResponsiveHelper.scrollOnPhone(context, Column(
            crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              // ── Title and search ───────────────────────────────────────────
              if (compact) ...[
                heading,
                const SizedBox(height: 14),
                search,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: heading),
                    const SizedBox(width: 16),
                    search,
                  ],
                ),
              const SizedBox(height: 20),

              // ── Tab bar ────────────────────────────────────────────────────
              StoreConnector<AppState, List<Appointment>>(
                distinct: true,
                converter: (store) => store.state.appointmentsState.appointments,
                builder: (context, all) {
                  // Counted in the builder, not the converter, so a change of
                  // period (a setState here) is reflected straight away.
                  final now = DateTime.now();
                  final shown = all.where(_inScope).toList();
                  final past = shown.where((a) => a.isPastAt(now)).length;
                  return _TabBar(
                    labels: [
                      'Future visits (${shown.length - past})',
                      'Past visits ($past)',
                      'Planned Treatments',
                    ],
                    selectedIndex: _selectedTab,
                    onTabChanged: (i) => setState(() => _selectedTab = i),
                  );
                },
              ),
              const SizedBox(height: 20),

              // ── Calendar content ───────────────────────────────────────────
              // Straight on the panel, as in the design: no box round it.
              ResponsiveHelper.fill(
                context,
                SizedBox(
                  width: double.infinity,
                  child: Column(
                    children: [
                      _CalendarHeader(
                        viewMode: _viewMode,
                        label: _query.trim().isEmpty
                            ? periodLabel(_viewMode, _anchor)
                            : 'All dates matching "${_query.trim()}"',
                        chipLabel: _shortDate(_anchor),
                        onPrevious: () => _step(-1),
                        onNext: () => _step(1),
                        onPickDate: _pickDate,
                        onViewModeChanged: (v) =>
                            setState(() => _viewMode = v),
                      ),
                      const Divider(height: 2, thickness: 2, color: _rule),
                      Expanded(
                        child: StoreConnector<AppState, _AppointmentsViewModel>(
                          converter: _AppointmentsViewModel.fromStore,
                          builder: (context, vm) => _AppointmentsBody(
                            vm: vm,
                            tab: _selectedTab,
                            period: _period,
                            periodName: _periodName(_viewMode),
                            query: _query.trim(),
                            onRetry: () => StoreProvider.of<AppState>(context)
                                .dispatch(const LoadAppointmentsAction()),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          )),
        ),
      ),
    );
  }
}

// The design's colours, shared with the patients, prescriptions and billing
// pages.
const Color _panelBg = Color(0xFFE3F5F6);
const Color _muted = Color(0xFF7C8B8D);
const Color _rule = Color(0xFFD3E6E7);
const Color _teal = Color(0xFF309CA3);
const Color _aqua = Color(0xFF6DD0D8);

/// The soft lift the design gives the view toggle and the date chip.
const List<BoxShadow> _lift = [
  BoxShadow(color: Color(0x22000000), blurRadius: 6, offset: Offset(0, 2)),
];

// ─── Search ────────────────────────────────────────────────────────────────────

/// Whether [a] matches what the doctor typed: every word must appear in the
/// patient's name, the reason for the visit or the status.
bool appointmentMatches(Appointment a, String query) {
  final haystack =
      '${a.patientName} ${a.reason ?? ''} ${a.statusLabel}'.toLowerCase();
  return query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .every(haystack.contains);
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.width = 300,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 40,
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) => TextField(
          controller: controller,
          onChanged: onChanged,
          style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            prefixIcon: const Icon(Icons.search, size: 18, color: AppTheme.textSecondary),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                  ),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: const BorderSide(color: AppTheme.divider),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: const BorderSide(color: AppTheme.divider),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Period (Day / Week / Month) ───────────────────────────────────────────────

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// The day, the week (Monday to Sunday) or the month around [anchor], as a
/// start-inclusive, end-exclusive range.
DateTimeRange periodFor(String viewMode, DateTime anchor) {
  final day = DateUtils.dateOnly(anchor);
  switch (viewMode) {
    case 'Week':
      final start = day.subtract(Duration(days: day.weekday - DateTime.monday));
      return DateTimeRange(start: start, end: DateUtils.addDaysToDate(start, 7));
    case 'Month':
      return DateTimeRange(
          start: DateTime(day.year, day.month),
          end: DateTime(day.year, day.month + 1));
    default:
      return DateTimeRange(start: day, end: DateUtils.addDaysToDate(day, 1));
  }
}

/// Moves [anchor] one day, week or month in [direction] (-1 or 1).
///
/// A month step keeps the day of the month (clamped: 31 Jan → 28/29 Feb), so
/// stepping away and back returns to the same day rather than the 1st.
DateTime stepAnchor(String viewMode, DateTime anchor, int direction) {
  switch (viewMode) {
    case 'Week':
      return DateUtils.addDaysToDate(anchor, 7 * direction);
    case 'Month':
      final first = DateTime(anchor.year, anchor.month + direction);
      final last = DateUtils.getDaysInMonth(first.year, first.month);
      return DateTime(first.year, first.month,
          anchor.day < last ? anchor.day : last);
    default:
      return DateUtils.addDaysToDate(anchor, direction);
  }
}

/// "29 October 2026", "26 Oct – 1 Nov 2026" or "October 2026".
String periodLabel(String viewMode, DateTime anchor) {
  final range = periodFor(viewMode, anchor);
  final start = range.start;
  switch (viewMode) {
    case 'Week':
      final last = DateUtils.addDaysToDate(range.end, -1);
      return '${_shortDate(start)} – ${_shortDate(last)} ${last.year}';
    case 'Month':
      return '${_monthNames[start.month - 1]} ${start.year}';
    default:
      return '${start.day} ${_monthNames[start.month - 1]} ${start.year}';
  }
}

String _shortDate(DateTime d) =>
    '${d.day} ${_monthNames[d.month - 1].substring(0, 3)}';

String _periodName(String viewMode) => viewMode.toLowerCase();

extension on Appointment {
  /// Whether the visit's day falls inside [range]. A visit with no date is in
  /// no period.
  bool isWithin(DateTimeRange range) {
    final d = date?.toLocal();
    if (d == null) return false;
    final day = DateTime(d.year, d.month, d.day);
    return !day.isBefore(range.start) && day.isBefore(range.end);
  }
}

// ─── Tab bar ──────────────────────────────────────────────────────────────────

class _TabBar extends StatelessWidget {

  const _TabBar({
    required this.labels,
    required this.selectedIndex,
    required this.onTabChanged,
  });
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onTabChanged;

  @override
  Widget build(BuildContext context) {
    final tabs = labels;
    const activeColor = _teal;
    // The design's 72px between tabs is wider than a phone; there the tabs
    // sit closer. Any window too narrow for them scrolls them sideways.
    final compact = ResponsiveHelper.isMobile(context);

    final row = Row(
        children: List.generate(tabs.length, (i) {
          final isSelected = i == selectedIndex;
          return GestureDetector(
            onTap: () => onTabChanged(i),
            child: Padding(
              padding: EdgeInsets.only(left: 4, right: compact ? 20 : 72),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      tabs[i],
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isSelected ? activeColor : _muted,
                      ),
                    ),
                  ),
                  Container(
                    height: 6,
                    width: 110,
                    decoration: BoxDecoration(
                      color: isSelected ? activeColor : Colors.transparent,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(4),
                        topRight: Radius.circular(4),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
    );
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _rule, width: 2)),
      ),
      child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: row),
    );
  }
}

// ─── Calendar header ──────────────────────────────────────────────────────────

class _CalendarHeader extends StatelessWidget {

  const _CalendarHeader({
    required this.viewMode,
    required this.label,
    required this.chipLabel,
    required this.onPrevious,
    required this.onNext,
    required this.onPickDate,
    required this.onViewModeChanged,
  });
  final String viewMode;

  /// The period on screen: "29 October 2026", "26 Oct – 1 Nov 2026" or
  /// "October 2026". It used to be a fixed "15 April 2026".
  final String label;
  final String chipLabel;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onPickDate;
  final ValueChanged<String> onViewModeChanged;

  @override
  Widget build(BuildContext context) {
    // On a phone the period and its arrows take one row, and the Day / Week /
    // Month toggle and the date chip the next.
    final compact = ResponsiveHelper.isMobile(context);
    final arrowsAndLabel = <Widget>[
          IconButton(
            tooltip: 'Previous ${viewMode.toLowerCase()}',
            visualDensity: VisualDensity.compact,
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left, size: 28, color: _muted),
          ),
          IconButton(
            tooltip: 'Next ${viewMode.toLowerCase()}',
            visualDensity: VisualDensity.compact,
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right, size: 28, color: _muted),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: compact ? 18 : 22, color: _muted),
            ),
          ),
    ];
    final dateChip = InkWell(
            onTap: onPickDate,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: _lift,
              ),
              child: Row(
                children: [
                  Image.asset('assets/calender.png',
                      width: 18, height: 18),
                  const SizedBox(width: 8),
                  Text(
                    chipLabel,
                    style: const TextStyle(fontSize: 16, color: _muted),
                  ),
                ],
              ),
            ),
          );
    final toggle = _ViewToggle(
        selected: viewMode, onChanged: onViewModeChanged, compact: compact);

    if (compact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: arrowsAndLabel),
            const SizedBox(height: 10),
            Row(children: [toggle, const SizedBox(width: 10), dateChip]),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 28, 0, 14),
      child: Row(
        children: [
          ...arrowsAndLabel,
          const SizedBox(width: 12),
          toggle,
          const SizedBox(width: 16),
          dateChip,
        ],
      ),
    );
  }
}

class _ViewToggle extends StatelessWidget {

  const _ViewToggle({
    required this.selected,
    required this.onChanged,
    this.compact = false,
  });
  final String selected;
  final ValueChanged<String> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    const options = ['Day', 'Week', 'Month'];
    const activeColor = _teal;

    // A white pill holding the three choices; the chosen one is a raised
    // teal pill inside it.
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: _lift,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: options.map((opt) {
          final isSelected = opt == selected;
          return GestureDetector(
            onTap: () => onChanged(opt),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 20),
              height: 40,
              decoration: BoxDecoration(
                color: isSelected ? activeColor : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                boxShadow: isSelected ? _lift : null,
              ),
              alignment: Alignment.center,
              child: Text(
                opt,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: isSelected ? Colors.white : _muted,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ─── Time grid ────────────────────────────────────────────────────────────────

class _TimeGrid extends StatelessWidget {

  const _TimeGrid({required this.appointments});
  final List<Appointment> appointments;

  /// Rows to draw: every hour that has a booking, widened to the 9am-12pm
  /// window from the design so the grid never collapses to a single row.
  List<int> get _hours {
    final booked = appointments.map((a) => a.hour).toSet();
    final start = [9, ...booked].reduce((a, b) => a < b ? a : b);
    final end = [12, ...booked].reduce((a, b) => a > b ? a : b);
    return [for (var h = start; h <= end; h++) h];
  }

  static String _hourLabel(int hour) {
    if (hour == 0) return '12 am';
    if (hour == 12) return '12 pm';
    return hour < 12 ? '$hour am' : '${hour - 12} pm';
  }

  @override
  Widget build(BuildContext context) {
    final hours = _hours;
    // A narrower hour gutter on a phone, to leave the cards room.
    final compact = ResponsiveHelper.isMobile(context);

    return Column(
      children: List.generate(hours.length, (i) {
        final hour = hours[i];
        final label = _hourLabel(hour);
        final appts = appointments.where((a) => a.hour == hour).toList();

        // An hour label in the gutter, a thin line down the gutter's edge,
        // and a rule under each hour, as in the design.
        // The gutter line is laid over the row rather than sized with it, so
        // the row is exactly as tall as its cards (measuring the cards'
        // intrinsic height under-counted wrapped text and overflowed).
        return Container(
          constraints: BoxConstraints(minHeight: compact ? 90 : 150),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: _rule, width: 2)),
          ),
          child: Stack(
            children: [
              Positioned(
                left: compact ? 51 : 72,
                top: 0,
                bottom: 0,
                child: Container(width: 1.5, color: const Color(0xFFC9DADB)),
              ),
              Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: compact ? 52 : 73.5,
                child: Padding(
                  padding: EdgeInsets.only(top: 14, left: compact ? 4 : 16),
                  child: Text(
                    label,
                    style: TextStyle(
                        fontSize: compact ? 13 : 16, color: _muted),
                  ),
                ),
              ),
              // Appointment cards
              Expanded(
                child: appts.isEmpty
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: compact
                            ? const EdgeInsets.fromLTRB(6, 14, 0, 8)
                            : const EdgeInsets.fromLTRB(32, 28, 16, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: appts
                              .map((a) => _AppointmentCard(data: a))
                              .toList(),
                        ),
                      ),
              ),
            ],
          ),
            ],
          ),
        );
      }),
    );
  }
}

// ─── Appointment card ─────────────────────────────────────────────────────────

class _AppointmentCard extends StatelessWidget {

  const _AppointmentCard({required this.data});
  final Appointment data;

  /// Opens the actions for this consultation.
  ///
  /// Deliberately a tap on the existing card rather than buttons added to it:
  /// the card layout is unchanged, it just does something now.
  void _openActions(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => _AppointmentActionsDialog(data: data),
    );
  }

  Widget _compactBody(TextStyle label, TextStyle value) {
    Widget field(String name, String text) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: label),
            const SizedBox(height: 2),
            Text(text,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: value),
          ],
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${data.timeRange}  ·  ${data.formattedDate}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.black),
              ),
            ),
            const SizedBox(width: 6),
            _StatusBadge(status: data.statusLabel),
            const SizedBox(width: 4),
            Image.asset('assets/arrow-actions-icon.png', width: 16, height: 16),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: field('Service', data.reason ?? 'Consultation')),
            const SizedBox(width: 10),
            Expanded(child: field('Patient', data.patientName)),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // The design's card: pale teal with a solid teal edge, four columns
    // split by thin grey rules.
    const bgColor = Color(0xFFCDEFF1);
    const leftBorder = _teal;
    const label = TextStyle(fontSize: 13, color: _muted);
    const value = TextStyle(fontSize: 12, color: Colors.black);
    final compact = ResponsiveHelper.isMobile(context);
    Widget rule() => Container(
          width: 1,
          height: 44,
          margin: const EdgeInsets.symmetric(horizontal: 16),
          color: const Color(0xFF9FB2B4),
        );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: GestureDetector(
        onTap: () => _openActions(context),
        behavior: HitTestBehavior.opaque,
        child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: compact
            ? const EdgeInsets.fromLTRB(12, 10, 10, 10)
            : const EdgeInsets.fromLTRB(16, 14, 12, 14),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(6),
          border: const Border(
            left: BorderSide(color: leftBorder, width: 4),
          ),
        ),
      // On a phone the four columns do not fit across: time, status and the
      // arrow go on top, the service and the patient under them.
      child: compact
          ? _compactBody(label, value)
          : Row(
        children: [
          // Time + Date
          SizedBox(
            width: 96,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(data.timeRange,
                    style: const TextStyle(fontSize: 14, color: _muted)),
                const SizedBox(height: 2),
                Text(
                  data.formattedDate,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.black,
                  ),
                ),
              ],
            ),
          ),
          rule(),

          // Service
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Service', style: label),
                const SizedBox(height: 4),
                Text(data.reason ?? 'Consultation',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: value),
              ],
            ),
          ),
          rule(),

          // Patient
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Patient', style: label),
                const SizedBox(height: 4),
                Text(data.patientName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: value),
              ],
            ),
          ),
          rule(),

          // Status
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Status', style: label),
              const SizedBox(height: 4),
              _StatusBadge(status: data.statusLabel),
            ],
          ),
          const SizedBox(width: 6),

          // Action icon
          Image.asset(
            'assets/arrow-actions-icon.png',
            width: 18,
            height: 18,
          ),
        ],
      ),
      ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
      decoration: BoxDecoration(
        color: _aqua,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            status,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w500,
              color: Colors.white,
            ),
          ),
         
        ],
      ),
    );
  }
}

// ─── Store bindings ───────────────────────────────────────────────────────────

class _AppointmentsViewModel {
  const _AppointmentsViewModel({
    required this.appointments,
    required this.isLoading,
    required this.hasLoadedOnce,
    this.errorMessage,
  });

  factory _AppointmentsViewModel.fromStore(Store<AppState> store) {
    final state = store.state.appointmentsState;
    return _AppointmentsViewModel(
      appointments: state.appointments,
      isLoading: state.isLoading,
      hasLoadedOnce: state.hasLoadedOnce,
      errorMessage: state.errorMessage,
    );
  }

  final List<Appointment> appointments;
  final bool isLoading;
  final bool hasLoadedOnce;
  final String? errorMessage;
}

/// Switches between the loading, error, empty and populated states of the
/// calendar area.
class _AppointmentsBody extends StatelessWidget {
  const _AppointmentsBody({
    required this.vm,
    required this.tab,
    required this.period,
    required this.periodName,
    required this.onRetry,
    this.query = '',
  });

  /// When not empty, visits matching it on any date replace the period.
  final String query;

  /// Only visits inside this day, week or month are shown.
  final DateTimeRange period;

  /// "day", "week" or "month", for the empty-state wording.
  final String periodName;

  final _AppointmentsViewModel vm;

  /// 0 future visits, 1 past visits, 2 planned treatments.
  final int tab;
  final VoidCallback onRetry;

  /// The selected tab's visits. The tabs used to only change colour, so all
  /// three showed the same list.
  List<Appointment> _visits() {
    final now = DateTime.now();
    final past = tab == 1;
    final list = vm.appointments
        .where((a) => (query.isEmpty ? a.isWithin(period) : appointmentMatches(a, query)) &&
            a.isPastAt(now) == past)
        .toList();
    final far = DateTime(9999);
    int byTime(Appointment a, Appointment b) {
      final c = (a.date ?? far).compareTo(b.date ?? far);
      return c != 0 ? c : (a.timeSlot ?? '').compareTo(b.timeSlot ?? '');
    }
    // Soonest first ahead; most recent first behind.
    list.sort(past ? (a, b) => byTime(b, a) : byTime);
    return list;
  }

  @override
  Widget build(BuildContext context) {
    // Only block the whole area on the very first load; later refreshes keep
    // the existing appointments on screen.
    if (vm.isLoading && !vm.hasLoadedOnce) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LogoLoader(),
              SizedBox(height: 16),
              // The API sleeps on Render's free tier, so the first request
              // after a while genuinely can take half a minute.
              Text(
                'Loading appointments…',
                style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    if (vm.errorMessage != null && vm.appointments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined,
                  size: 40, color: AppTheme.textSecondary),
              const SizedBox(height: 12),
              Text(
                vm.errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }

    if (tab == 2) {
      return const _TabNotice(
        icon: Icons.medical_services_outlined,
        title: 'No planned treatments yet',
        detail: 'Treatment plans are not stored by the platform yet, so there '
            'is nothing to list here.',
      );
    }

    final visits = _visits();
    if (query.isNotEmpty && visits.isEmpty) {
      return _TabNotice(
        icon: Icons.search_off_rounded,
        title: tab == 1
            ? 'No past visits match "$query"'
            : 'No upcoming visits match "$query"',
        detail: "Search looks at the patient's name, the reason for the visit "
            'and its status, across all dates.',
      );
    }
    if (vm.appointments.isNotEmpty && visits.isEmpty) {
      return tab == 1
          ? _TabNotice(
              icon: Icons.history_rounded,
              title: 'No past visits this $periodName',
              detail: 'Completed consultations and appointments whose day has '
                  'passed appear here. Use the arrows to look further back.',
            )
          : _TabNotice(
              icon: Icons.event_available_outlined,
              title: 'No upcoming visits this $periodName',
              detail: 'Use the arrows or switch to Week or Month to look '
                  'further ahead.',
            );
    }

    if (vm.appointments.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.event_available_outlined,
                  size: 40, color: AppTheme.textSecondary),
              SizedBox(height: 12),
              Text(
                'No appointments waiting for you',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              SizedBox(height: 6),
              // Worth spelling out: the endpoint only returns appointments the
              // doctor has not accepted yet, so an empty list is not the same
              // as an empty diary.
              Text(
                'Appointments appear here until you accept them.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      child: _TimeGrid(appointments: visits),
    );
  }
}

class _TabNotice extends StatelessWidget {
  const _TabNotice({required this.icon, required this.title, required this.detail});

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: AppTheme.textSecondary),
            const SizedBox(height: 12),
            Text(title,
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary)),
            const SizedBox(height: 6),
            Text(detail,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 13, color: AppTheme.textSecondary)),
          ],
        ),
      ),
    );
  }
}

// ─── Appointment actions ──────────────────────────────────────────────────────

/// What the doctor can do with a consultation, opened by tapping its card.
///
/// Only the two things the API supports are offered. Accepting acknowledges
/// the consultation; completing it finalises payment on the backend and can
/// trigger the prescription flow, so it confirms first and cannot be undone.
class _AppointmentActionsDialog extends StatelessWidget {
  const _AppointmentActionsDialog({required this.data});

  final Appointment data;

  Future<void> _complete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mark this consultation complete?'),
        content: Text(
          'This finalises payment for ${data.patientName} and cannot be '
          'undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Complete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    // The dialog stays open with a spinner until the server answers, then
    // closes and says how it went (see onDidChange below). Closing at once
    // hid a refusal completely.
    StoreProvider.of<AppState>(context)
        .dispatch(CompleteAppointmentAction(appointmentId: data.id));
  }

  /// Why "Mark complete" is not offered, or null when it is.
  String? get _cannotCompleteReason => switch (data.status) {
        'pending_payment' =>
          'Can be completed once the patient has paid for it.',
        'completed' => 'This consultation is completed.',
        'cancelled' => 'This appointment was cancelled.',
        _ => null,
      };

  Future<void> _accept(BuildContext context) async {
    final result = Completer<void>();
    StoreProvider.of<AppState>(context).dispatch(
        AcceptAppointmentAction(appointmentId: data.id, result: result));
    // The dialog closes at once, so report through the navigator, which
    // outlives it.
    final nav = Navigator.of(context);
    nav.pop();
    try {
      await result.future;
      if (!nav.mounted) return;
      AppFeedback.success(nav.context,
          'Appointment with ${data.patientName} accepted. The patient will be notified.');
    } catch (e) {
      if (!nav.mounted) return;
      AppFeedback.error(nav.context, e, title: 'Appointment not accepted');
    }
  }

  @override
  Widget build(BuildContext context) {
    return StoreConnector<AppState, ({bool busy, String? error})>(
      distinct: true,
      converter: (store) => (
        busy: store.state.appointmentsState.pendingActionIds.contains(data.id),
        error: store.state.appointmentsState.errorMessage,
      ),
      onDidChange: (previous, current) {
        // Only the complete call keeps this dialog open while it runs.
        if (previous?.busy != true || current.busy) return;
        final nav = Navigator.of(context);
        nav.pop();
        if (current.error == null) {
          AppFeedback.success(nav.context,
              'Consultation with ${data.patientName} marked complete');
        } else {
          AppFeedback.error(nav.context, current.error!,
              title: 'Consultation not completed');
        }
      },
      builder: (context, vm) {
        final isBusy = vm.busy;
        final reason = _cannotCompleteReason;
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(data.patientName),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _line('When', '${data.formattedDate} ${data.timeRange}'),
              if (data.reason != null) _line('Reason', data.reason!),
              _line('Status', data.statusLabel),
              if (data.patientPhone != null) _line('Phone', data.patientPhone!),
              if (data.patientEmail != null) _line('Email', data.patientEmail!),
              if (reason != null) ...[
                const SizedBox(height: 6),
                Text(reason,
                    style: const TextStyle(
                        fontSize: 12, color: AppTheme.textSecondary)),
              ],
            ],
          ),
          actions: isBusy
              ? const [
                  Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ]
              : [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                  // Already-accepted consultations do not come back from this
                  // endpoint, so this is always the un-accepted case.
                  if (!data.doctorAccepted &&
                      data.status != 'completed' &&
                      data.status != 'cancelled')
                    TextButton(
                      onPressed: () => _accept(context),
                      child: const Text('Accept'),
                    ),
                  if (data.canComplete)
                    FilledButton(
                      onPressed: () => _complete(context),
                      child: const Text('Mark complete'),
                    ),
                ],
        );
      },
    );
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: RichText(
          text: TextSpan(
            style: const TextStyle(fontSize: 13, color: AppTheme.textPrimary),
            children: [
              TextSpan(
                text: '$label: ',
                style: const TextStyle(color: AppTheme.textSecondary),
              ),
              TextSpan(text: value),
            ],
          ),
        ),
      );
}
