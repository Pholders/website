import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';

import '../../../../app/app_state.dart';
import '../../../../core/api/api_exception.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/network/api_exception.dart' as net;
import '../../../../core/realtime/realtime_gateway.dart';
import '../../../../shared/utils/dialogs.dart';
import '../../../../shared/utils/responsive_helper.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/dashboard_frame.dart';
import '../data/models/pharmacy_order.dart';
import '../data/order_workflow_api.dart';
import '../../../../shared/widgets/logo_loader.dart';

/// Pharmacy Order Detail page matching the Figma design.
///
/// Shows full order information including patient info, items table,
/// totals, linked prescription, and payment information.
///
/// It is not a page of its own: Manage Orders shows it in place of its
/// table when an order is opened, with the order's steps on its track.
class OrderDetailPage extends StatefulWidget {
  const OrderDetailPage(
      {super.key, required this.orderId, this.onChanged, this.onLoaded});
  final String orderId;

  /// Called with the patient's name once the order has loaded, for the
  /// page's heading.
  final ValueChanged<String>? onLoaded;

  /// Called after this order is changed here, so the list and its track
  /// catch up.
  final VoidCallback? onChanged;

  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage> {
  final _api = OrderWorkflowApi(sl<Dio>());
  final _realtime = sl<RealtimeGateway>();
  OrderJson _order = const {};
  List<OrderJson> _history = const [];
  List<String> _allowedTransitions = const [];
  OrderJson? _dispenseSuggestions;
  bool _loading = true;
  bool _acting = false;
  String? _error;
  String? _connectedToken;
  // ─── Colors ──────────────────────────────────────────────────────────────
  static const Color _teal = Color(0xFF309CA3);
  static const Color _tealBorder = Color(0xFF6DD0D8);
  static const Color _textDark = Color(0xFF1F2937);
  static const Color _textMuted = Color(0xFF6B7280);
  static const Color _fieldBg = Color(0xFFE8F8F8);
  static const Color _tableBg = Color(0xFFE8F8F8);

  @override
  void initState() {
    super.initState();
    _loadOrder();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final token = StoreProvider.of<AppState>(context).state.authState.token;
    if (token != null && token != _connectedToken) {
      _connectedToken = token;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _realtime.connect(
          token,
          onOrderEvent: (_, __) => _loadOrder(),
          onReconnect: _loadOrder,
        );
      });
    }
  }

  @override
  void dispose() {
    _realtime.disconnect();
    super.dispose();
  }

  Future<void> _loadOrder() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.fetchOrder(widget.orderId);
      OrderJson metadata = const {};
      try {
        metadata = await _api.fetchStatuses();
      } catch (_) {
        // Order details and history are still useful without action metadata.
      }
      if (!mounted) return;
      setState(() {
        _order = _asMap(data['order']);
        _history = _asMapList(data['history']);
        final transitions = _asMap(metadata['allowedTransitions']);
        final allowed = transitions[_status];
        _allowedTransitions = allowed is List
            ? allowed.whereType<String>().toList(growable: false)
            : const [];
      });
      widget.onLoaded?.call(_title);
    } on DioException catch (error) {
      if (mounted) setState(() => _error = ApiException.fromDio(error).message);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _status => _value(_order, ['status'], fallback: 'unknown');

  Map<String, dynamic> get _patient => _asMap(_order['patient']);

  Map<String, dynamic> get _prescription => _asMap(_order['prescription']);

  List<OrderJson> get _orderItems => _asMapList(
        _order['items'] ??
            _order['medicines'] ??
            _order['prescription_items'] ??
            _prescription['items'],
      );

  /// The patient's details the order carries; null when it carries none.
  Widget? _buildPatientInformation() {
    final fields = <(String, String)>[
      if (_patientName != null) ('Patient', _patientName!),
      (
        'Phone',
        _value(_patient, ['phone', 'phone_number', 'phoneNumber'],
            fallback: _value(_order, ['patient_phone']))
      ),
      ('Email', _value(_patient, ['email'],
          fallback: _value(_order, ['patient_email']))),
    ].where((field) => field.$2.isNotEmpty).toList();
    if (fields.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Patient Information'),
        const SizedBox(height: 12),
        for (final (label, value) in fields) _buildField(label, value),
      ],
    );
  }

  Widget? _buildWorkflowActions() {
    final actions = <Widget>[];
    for (final status in _allowedTransitions) {
      if (status == 'rejected') continue;
      actions.add(
        Padding(
          padding: const EdgeInsets.only(right: 8, bottom: 8),
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _teal,
              shape: const StadiumBorder(),
            ),
            onPressed: _acting ? null : () => _transition(status),
            child: Text(_actionLabel(status)),
          ),
        ),
      );
    }
    if (_allowedTransitions.contains('rejected')) {
      actions.add(
        Padding(
          padding: const EdgeInsets.only(right: 8, bottom: 8),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFDC2626),
              side: const BorderSide(color: Color(0xFFF5B5B5)),
              shape: const StadiumBorder(),
            ),
            onPressed: _acting ? null : () => _transition('rejected'),
            child: const Text('Reject'),
          ),
        ),
      );
    }
    if (_status == 'preparing') {
      actions.add(
        Padding(
          padding: const EdgeInsets.only(right: 8, bottom: 8),
          child: OutlinedButton.icon(
            onPressed: _acting ? null : _loadDispenseSuggestions,
            icon: const Icon(Icons.medication_outlined),
            label: const Text('Dispense items'),
          ),
        ),
      );
    }
    if (actions.isEmpty && _dispenseSuggestions == null) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Order Actions'),
        const SizedBox(height: 8),
        Wrap(children: actions),
        if (_acting) const LinearProgressIndicator(),
        if (_dispenseSuggestions != null) _buildDispenseSuggestions(),
      ],
    );
  }

  Widget _buildDispenseSuggestions() {
    final suggestions = _dispenseSuggestions!;
    final lines = _suggestionLines(suggestions);
    final noMatch = suggestions['noMatch'] ?? suggestions['no_match'];
    final already =
        suggestions['alreadyDispensed'] ?? suggestions['already_dispensed'];
    final alreadyDispensed = already == true ||
        already is List && already.isNotEmpty ||
        already is Map && already.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '${_value(line, [
                      'medicine_name',
                      'name',
                      'medication'
                    ], fallback: 'Medicine')} · '
                '${_candidateItems(line).where((candidate) => _inventoryItemId(candidate).isNotEmpty).length} inventory matches',
                style: const TextStyle(fontSize: 13, color: _textMuted),
              ),
            ),
          if (noMatch is List && noMatch.isNotEmpty)
            Text('${noMatch.length} item(s) have no inventory match.',
                style: const TextStyle(color: Colors.redAccent)),
          if (alreadyDispensed)
            const Text('These items have already been dispensed.'),
          if (!alreadyDispensed && lines.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _acting ? null : _confirmDispense,
                icon: const Icon(Icons.check),
                label: const Text('Confirm dispense'),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _loadDispenseSuggestions() async {
    setState(() => _acting = true);
    try {
      final data = await _api.fetchDispenseSuggestions(widget.orderId);
      if (mounted) setState(() => _dispenseSuggestions = data);
    } on DioException catch (error) {
      if (mounted) {
        AppFeedback.error(context, _plain(error),
            title: 'Stock matches not loaded');
      }
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _confirmDispense() async {
    final suggestions = _dispenseSuggestions;
    if (suggestions == null) return;
    final lines = _suggestionLines(suggestions);
    final matchedLines = lines
        .where((line) => _candidateItems(line)
            .any((candidate) => _inventoryItemId(candidate).isNotEmpty))
        .toList(growable: false);
    if (matchedLines.isEmpty) {
      _showMessage('No matched items are available to dispense.');
      return;
    }
    final selections = <int, String>{};
    final quantities = <int, TextEditingController>{};
    for (var index = 0; index < matchedLines.length; index++) {
      final line = matchedLines[index];
      final candidates = _candidateItems(line)
          .where((candidate) => _inventoryItemId(candidate).isNotEmpty)
          .toList(growable: false);
      selections[index] = _inventoryItemId(candidates.first);
      quantities[index] = TextEditingController(
        text:
            '${line['quantity'] ?? line['prescribed_quantity'] ?? line['prescribedQuantity'] ?? ''}',
      );
    }
    final payload = await showDialogThenDispose<List<OrderJson>>(
      context: context,
      controllers: quantities.values,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Confirm dispensing'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var index = 0; index < matchedLines.length; index++)
                    _buildDispenseLine(
                      matchedLines[index],
                      index,
                      selections,
                      quantities,
                      () => setDialogState(() {}),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final items = <OrderJson>[];
                for (var index = 0; index < matchedLines.length; index++) {
                  final line = matchedLines[index];
                  final prescriptionItemId = _value(
                    line,
                    ['prescription_item_id', 'prescriptionItemId', 'id'],
                    fallback: _value(_asMap(line['prescription_item']), ['id']),
                  );
                  final inventoryItemId = selections[index] ?? '';
                  final quantity = int.tryParse(quantities[index]!.text);
                  if (prescriptionItemId.isEmpty ||
                      inventoryItemId.isEmpty ||
                      quantity == null ||
                      quantity <= 0) {
                    continue;
                  }
                  items.add({
                    'prescription_item_id':
                        int.tryParse(prescriptionItemId) ?? prescriptionItemId,
                    'inventory_item_id':
                        int.tryParse(inventoryItemId) ?? inventoryItemId,
                    'quantity': quantity,
                  });
                }
                Navigator.pop(context, items);
              },
              child: const Text('Confirm'),
            ),
          ],
        ),
      ),
    );
    if (payload == null || payload.isEmpty || !mounted) return;
    await _runAction(() => _api.dispenseItems(widget.orderId, payload),
        success: 'Items dispensed and taken off your stock.');
    await _loadDispenseSuggestions();
  }

  Widget _buildDispenseLine(
    OrderJson line,
    int index,
    Map<int, String> selections,
    Map<int, TextEditingController> quantities,
    VoidCallback onChanged,
  ) {
    final candidates = _candidateItems(line)
        .where((candidate) => _inventoryItemId(candidate).isNotEmpty)
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_value(line, ['medicine_name', 'name', 'medication'],
            fallback: 'Medicine')),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: selections[index],
          decoration: const InputDecoration(labelText: 'Inventory item'),
          items: [
            for (final candidate in candidates)
              DropdownMenuItem(
                value: _inventoryItemId(candidate),
                child: Text(_value(
                  _asMap(candidate['inventory_item']).isNotEmpty
                      ? _asMap(candidate['inventory_item'])
                      : candidate,
                  ['name', 'item_name', 'medicine_name'],
                  fallback: 'Inventory item',
                )),
              ),
          ],
          onChanged: (value) {
            selections[index] = value ?? '';
            onChanged();
          },
        ),
        TextField(
          controller: quantities[index],
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Quantity'),
        ),
        const Divider(),
      ],
    );
  }

  Widget _buildStatusHistory() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Status History'),
        const SizedBox(height: 12),
        for (final entry in _history)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.circle, size: 10, color: _teal),
              title:
                  Text(_label(_value(entry, ['status'], fallback: 'Updated'))),
              subtitle: Text([
                _value(entry, ['created_at', 'createdAt', 'timestamp']),
                _value(entry, ['notes', 'reason', 'actor_name']),
              ].where((value) => value.isNotEmpty).join(' · ')),
            ),
      ],
    );
  }

  Future<void> _transition(String nextStatus) async {
    String? response;
    if (nextStatus == 'accepted') {
      response = await _showAcceptDialog();
      if (response == null) return;
      final fields = response.split('\u0000');
      final amount = num.tryParse(fields.first.trim());
      if (amount == null) {
        _showMessage('Enter a valid quote amount.');
        return;
      }
      await _runAction(
        () => _api.acceptOrder(
          widget.orderId,
          totalAmount: amount,
          notes: fields.length > 1 ? fields[1] : null,
        ),
        success: 'Order accepted.',
      );
      return;
    }
    if (nextStatus == 'rejected') {
      response = await _showTextDialog('Reject order', 'Reason');
      if (response == null || response.trim().isEmpty) return;
      await _runAction(
          () => _api.rejectOrder(widget.orderId, response!.trim()),
          success: 'Order rejected.');
      return;
    }
    if (nextStatus == 'cancelled') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cancel order?'),
          content: const Text('This action cannot be undone.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep order'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cancel order'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await _runAction(() => _api.updateStatus(widget.orderId, nextStatus),
        success: nextStatus == 'cancelled'
            ? 'Order cancelled.'
            : 'Order marked as ${_label(nextStatus)}.');
  }

  /// Runs an order change and says how it went (SRS BR-040): [success] as a
  /// toast, or a dialog that stays until closed if it failed.
  Future<void> _runAction(
    Future<OrderJson> Function() action, {
    required String success,
  }) async {
    setState(() => _acting = true);
    try {
      await action();
      await _loadOrder();
      widget.onChanged?.call();
      if (mounted) AppFeedback.success(context, success);
    } on DioException catch (error) {
      if (mounted) {
        AppFeedback.error(context, _plain(error), title: 'Order not updated');
      }
    } catch (error) {
      if (mounted) AppFeedback.error(context, error, title: 'Order not updated');
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<String?> _showAcceptDialog() async {
    final amountController = TextEditingController(
      text: _value(_order, ['total_amount', 'total', 'amount']),
    );
    final notesController = TextEditingController();
    return showDialogThenDispose<String>(
      context: context,
      controllers: [amountController, notesController],
      builder: (context) => AlertDialog(
        title: const Text('Accept order'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Total quote'),
            ),
            TextField(
              controller: notesController,
              decoration: const InputDecoration(labelText: 'Notes'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              '${amountController.text}\u0000${notesController.text}',
            ),
            child: const Text('Accept'),
          ),
        ],
      ),
    );
  }

  Future<String?> _showTextDialog(String title, String label) async {
    final controller = TextEditingController();
    return showDialogThenDispose<String>(
      context: context,
      controllers: [controller],
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }


  /// A hint about what was entered or what is possible: nothing failed.
  void _showMessage(String message) => AppFeedback.info(context, message);

  /// This page's client reports failures in its own shape; this gives
  /// [AppFeedback] what it needs to word them plainly: the server's reason for
  /// a refusal, and no raw text for a dropped connection or a server fault.
  static net.ApiException _plain(DioException error) {
    final legacy = ApiException.fromDio(error);
    return net.ApiException(
      message: legacy.message,
      statusCode: legacy.statusCode,
      kind: switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout =>
          net.ApiErrorKind.timeout,
        DioExceptionType.connectionError => net.ApiErrorKind.network,
        _ => legacy.statusCode != null
            ? net.ApiErrorKind.http
            : net.ApiErrorKind.unknown,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: LogoLoader());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _loadOrder,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    final stopped = _buildStoppedNotice();
    // The way back and the patient's name are in Manage Orders' heading,
    // and the order's steps on its track; only the details scroll here.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (stopped != null) ...[
          stopped,
          const SizedBox(height: 12),
        ],
        Expanded(child: _buildDetailCard(context)),
      ],
    );
  }

  // ─── Page Header ─────────────────────────────────────────────────────────

  /// The patient's name, from the nested record or the flat fields.
  String? get _patientName {
    final nested = _value(_patient, ['name', 'full_name', 'fullName']);
    if (nested.isNotEmpty) return nested;
    final flat = [
      _value(_order, ['patient_first_name']),
      _value(_order, ['patient_last_name']),
    ].where((part) => part.isNotEmpty).join(' ');
    return flat.isEmpty ? null : flat;
  }

  /// The patient's name, as the page names the order.
  String get _title => _patientName ?? 'Unknown patient';

  // ─── Stopped ───────────────────────────────────────────────────────────

  /// For an order that was stopped, what happened and why; null otherwise.
  Widget? _buildStoppedNotice() {
    final stopped = {
      'cancelled': 'This order was cancelled.',
      'rejected': 'This order was declined.',
      'claim_rejected': 'The medical aid rejected the claim for this order.',
    }[_status];
    if (stopped == null) return null;
    final reason = _value(_order, ['rejection_reason', 'reason']);
    return Container(
      key: const ValueKey('order-stopped'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        reason.isEmpty ? stopped : '$stopped Reason: $reason',
        style: const TextStyle(fontSize: 13, color: Color(0xFF991B1B)),
      ),
    );
  }

  // ─── Detail Card ─────────────────────────────────────────────────────────
  Widget _buildDetailCard(BuildContext context) {
    // The teal edge is a border rather than a strip sized by IntrinsicHeight,
    // which under-measured wrapped text (a long email) and cut the card short.
    // It fills the space it is given, and the details scroll inside it.
    // The way back and the share, print and call buttons sit above the page.
    final pad = ResponsiveHelper.isMobile(context) ? 14.0 : 24.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(25),
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(left: BorderSide(color: _tealBorder, width: 11)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                key: const ValueKey('order-details-scroll'),
                padding: EdgeInsets.all(pad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildOrderMeta(),
                    // Each section shows only when this order has
                    // something for it.
                    for (final section in [
                      _buildPatientInformation(),
                      _buildWorkflowActions(),
                      if (_orderItems.isNotEmpty) _buildItemsSection(),
                      _buildFulfilment(),
                      _buildTotalSection(),
                      if (_prescription.isNotEmpty)
                        _buildLinkedPrescription(),
                      _buildPaymentInformation(),
                      if (_history.isNotEmpty) _buildStatusHistory(),
                    ].whereType<Widget>()) ...[
                      const SizedBox(height: 24),
                      section,
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Order Meta ──────────────────────────────────────────────────────────
  Widget _buildOrderMeta() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Placed on: ${_placedOn(_value(_order, [
                      'created_at',
                      'createdAt',
                      'created_on'
                    ], fallback: 'Not provided'))}',
                style: TextStyle(fontSize: 12, color: _textMuted),
              ),
              const SizedBox(height: 10),
              // Current status, named and coloured as the list names it.
              StatusChip.coloured(
                label: PharmacyOrder.statusFrom(_status).label,
                colour: orderStatusColour(PharmacyOrder.statusFrom(_status)),
              ),
            ],
          ),
        ),
        Text(
          _label(_value(_order, ['fulfillment_type', 'fulfillmentType'],
              fallback: 'Fulfillment not provided')),
          style: TextStyle(fontSize: 13, color: _textMuted),
        ),
      ],
    );
  }

  // ─── Section Title ───────────────────────────────────────────────────────
  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: _textDark,
      ),
    );
  }

  // ─── Field Row ───────────────────────────────────────────────────────────
  Widget _buildField(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: _textMuted),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _fieldBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                value,
                style: const TextStyle(fontSize: 13, color: _textDark),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Items Section ───────────────────────────────────────────────────────
  Widget _buildItemsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _buildSectionTitle('Items'),
            const SizedBox(width: 4),
            Text('(${_orderItems.length})',
                style: TextStyle(fontSize: 14, color: _textMuted)),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: _tableBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              // Header
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    SizedBox(width: 24),
                    const Expanded(
                      flex: 3,
                      child: const Text('Medicine',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _textMuted)),
                    ),
                    const Expanded(
                      flex: 2,
                      child: const Text('Dosage',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _textMuted)),
                    ),
                    const Expanded(
                      flex: 1,
                      child: const Text('Qty',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _textMuted)),
                    ),
                    const Expanded(
                      flex: 2,
                      child: const Text('Price',
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _textMuted)),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFD1F5F5)),
              for (var index = 0; index < _orderItems.length; index++)
                _buildItemRow(
                  '${index + 1}.',
                  _value(_orderItems[index],
                      ['medicine_name', 'name', 'medication'],
                      fallback: 'Medicine'),
                  _value(_orderItems[index], ['dosage', 'strength'],
                      fallback: '-'),
                  '${_orderItems[index]['quantity'] ?? '-'}',
                  '${_orderItems[index]['price'] ?? _orderItems[index]['unit_price'] ?? '-'}',
                ),
            ],
          ),
        ),
      ],
    );
  }

  // ─── Fulfilment ──────────────────────────────────────────────────────────

  /// How the patient gets the order, and where, if they said.
  Widget? _buildFulfilment() {
    final type = _value(_order, ['fulfillment_type', 'fulfillmentType']);
    if (type.isEmpty) return null;
    final delivery = type.toLowerCase().contains('deliver');
    final address = _value(_order, ['delivery_address', 'deliveryAddress', 'address']);
    final note = switch (_status) {
      'ready' => delivery
          ? 'Ready to go out for delivery.'
          : 'Ready and waiting for the patient to collect.',
      'picked_up' => delivery ? 'Delivered.' : 'Collected by the patient.',
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(delivery ? 'Delivery' : 'Collection'),
        const SizedBox(height: 12),
        _buildField('Method', delivery ? 'Delivery' : 'In-store pickup'),
        if (delivery && address.isNotEmpty) _buildField('Address', address),
        if (note != null)
          Text(note, style: const TextStyle(fontSize: 13, color: _textMuted)),
      ],
    );
  }

  Widget _buildItemRow(
      String num, String name, String dosage, String qty, String price) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(num, style: TextStyle(fontSize: 12, color: _textMuted)),
          ),
          Expanded(
            flex: 3,
            child: Text(name,
                style: const TextStyle(fontSize: 13, color: _textDark)),
          ),
          Expanded(
            flex: 2,
            child:
                Text(dosage, style: TextStyle(fontSize: 13, color: _textMuted)),
          ),
          Expanded(
            flex: 1,
            child: Text(qty,
                style: const TextStyle(fontSize: 13, color: _textDark)),
          ),
          Expanded(
            flex: 2,
            child: Text(price,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 13, color: _textDark)),
          ),
        ],
      ),
    );
  }

  // ─── Total Section ───────────────────────────────────────────────────────
  Widget? _buildTotalSection() {
    final subtotal = _value(_order, ['subtotal']);
    final delivery = _value(_order, ['delivery_fee', 'deliveryFee']);
    final total = _value(_order, ['total_amount', 'total', 'amount']);
    final share = _value(_order, ['patient_responsibility']);
    if (subtotal.isEmpty && delivery.isEmpty && total.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Total'),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: _tableBg,
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              if (subtotal.isNotEmpty) _buildTotalRow('Subtotal', subtotal),
              if (delivery.isNotEmpty) _buildTotalRow('Delivery', delivery),
              if (total.isNotEmpty) ...[
                if (subtotal.isNotEmpty || delivery.isNotEmpty)
                  const Divider(height: 16, color: Color(0xFFD1F5F5)),
                _buildTotalRow('Total', total, bold: true),
              ],
              if (share.isNotEmpty) _buildTotalRow('Patient pays', share),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTotalRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
              color: _textMuted,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: _textDark,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Linked Prescription ─────────────────────────────────────────────────
  Widget _buildLinkedPrescription() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Linked Prescription'),
        const SizedBox(height: 12),
        for (final (label, value) in [
          (
            'Prescription',
            _value(_prescription, ['prescription_number', 'number', 'id'])
          ),
          (
            'Issued by',
            _value(_asMap(_prescription['doctor']), ['name', 'full_name'],
                fallback:
                    _value(_prescription, ['doctor_name', 'prescriber']))
          ),
        ])
          if (value.isNotEmpty) _buildField(label, value),
      ],
    );
  }

  // ─── Payment Information ─────────────────────────────────────────────────
  Widget? _buildPaymentInformation() {
    final rows = [
      ('Payment Method', _label(_value(_order, ['payment_type']))),
      ('Status', _label(_value(_order, ['payment_status']))),
      ('Transaction ID', _value(_order, ['transaction_id', 'transactionId'])),
    ].where((row) => row.$2.isNotEmpty).toList();
    if (rows.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Payment Information'),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: _tableBg,
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              for (final (label, value) in rows) _buildTotalRow(label, value),
            ],
          ),
        ),
      ],
    );
  }

}

// ─── Helper widgets ──────────────────────────────────────────────────────────

String _label(String value) => value
    .split('_')
    .map((part) =>
        part.isEmpty ? part : '${part[0].toUpperCase()}${part.substring(1)}')
    .join(' ');

String _value(Map<String, dynamic> data, List<String> keys,
    {String fallback = ''}) {
  for (final key in keys) {
    final value = data[key];
    if (value != null && '$value'.isNotEmpty) return '$value';
  }
  return fallback;
}

Map<String, dynamic> _asMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.map((key, value) => MapEntry('$key', value));
  return <String, dynamic>{};
}

List<OrderJson> _asMapList(dynamic value) {
  if (value is! List) return const [];
  return value.map((item) => _asMap(item)).toList(growable: false);
}

List<OrderJson> _suggestionLines(OrderJson data) => _asMapList(
      data['lines'] ??
          data['medicineLines'] ??
          data['medicine_lines'] ??
          data['items'],
    );

List<OrderJson> _candidateItems(OrderJson line) => _asMapList(
      line['candidateInventoryItems'] ??
          line['candidate_inventory_items'] ??
          line['candidateItems'] ??
          line['candidate_items'] ??
          line['candidates'],
    );

String _inventoryItemId(OrderJson candidate) => _value(
      candidate,
      ['inventory_item_id', 'inventoryItemId', 'id'],
      fallback: _value(_asMap(candidate['inventory_item']), ['id']),
    );

/// What the button for moving an order on to [status] says: what the
/// pharmacist does, in the list's words, not the status it lands in.
String _actionLabel(String status) => switch (status) {
      'accepted' => 'Accept',
      'preparing' => 'Start preparing',
      'ready' => 'Mark ready',
      'picked_up' => 'Collected',
      'cancelled' => 'Cancel order',
      _ => _label(status),
    };

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "15 Dec 2026 · 12:00" from the server's timestamp, in local time; anything
/// that is not a timestamp is shown as it came.
String _placedOn(String raw) {
  final at = DateTime.tryParse(raw)?.toLocal();
  if (at == null) return raw;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${at.day} ${_months[at.month - 1]} ${at.year} · '
      '${two(at.hour)}:${two(at.minute)}';
}

/// An order status's colour, shared by the list and the order's own page.
Color orderStatusColour(OrderStatus status) => switch (status) {
      OrderStatus.pending => const Color(0xFFFBBF24),
      OrderStatus.ready => const Color(0xFF34D399),
      OrderStatus.awaitingClaim ||
      OrderStatus.claimApproved =>
        const Color(0xFF8B5CF6),
      OrderStatus.claimRejected ||
      OrderStatus.cancelled ||
      OrderStatus.rejected =>
        const Color(0xFFDC2626),
      OrderStatus.preparing => const Color(0xFFF97316),
      OrderStatus.pickedUp => const Color(0xFF9CA3AF),
      _ => const Color(0xFF3B82F6),
    };
