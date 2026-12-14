import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../shared/theme/app_theme.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../doctor/notifications/data/doctor_notifications_repository.dart';
import '../data/pharmacy_notifications_repository.dart';
import '../../../../shared/widgets/logo_loader.dart';
import '../../../../shared/widgets/page_search_field.dart';

/// The pharmacy's notifications, from /users/pharmacy/notifications: orders
/// to review and cancelled ones, prescriptions patients ask it to dispense,
/// and changes to its compliance standing. New ones arrive over the socket
/// while the page is open.
///
/// It used to show seven invented notifications ("Prescription order from
/// Dr. Smith", a counterfeit-medicine alert, a maintenance window), and
/// reading or deleting one changed only the screen.
class PharmacyNotificationsPage extends StatefulWidget {
  const PharmacyNotificationsPage({super.key, this.repository});

  final PharmacyNotificationsRepository? repository;

  @override
  State<PharmacyNotificationsPage> createState() => _PharmacyNotificationsPageState();
}

class _PharmacyNotificationsPageState extends State<PharmacyNotificationsPage> {
  late final PharmacyNotificationsRepository _repo =
      widget.repository ?? sl<PharmacyNotificationsRepository>();

  List<DoctorNotification> notifications = const [];
  bool _loading = true;
  String? _error;
  String selectedFilter = 'all';
  int? expandedNotificationId;

  StreamSubscription<DoctorNotification>? _arrivals;

  @override
  void initState() {
    super.initState();
    _load();
    // One that happens while the page is open goes to the top of the list.
    _arrivals = _repo.arrived.listen((n) {
      if (!mounted || notifications.any((x) => x.id == n.id)) return;
      setState(() => notifications = [n, ...notifications]);
    });
  }

  @override
  void dispose() {
    _arrivals?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _repo.fetch();
      if (!mounted) return;
      setState(() {
        notifications = rows;
        _loading = false;
      });
    } catch (e) {
      // Whatever went wrong, stop loading: a spinner that never ends looks
      // like the page is still working.
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException
            ? e.message
            : 'Your notifications could not be loaded.';
      });
    }
  }

  int get _unread => notifications.where((n) => !n.isRead).length;

  /// What the search box holds: it narrows the open filter's list.
  String _query = '';

  List<DoctorNotification> get filteredNotifications {
    final shown = switch (selectedFilter) {
      'all' => notifications,
      'unread' => notifications.where((n) => !n.isRead),
      _ => notifications.where((n) => n.kind.name == selectedFilter),
    };
    return shown
        .where((n) => matchesSearch(_query, [n.title, n.message]))
        .toList();
  }

  /// Applies [change] at once, saves it, and puts the list back with a
  /// message if the server refuses.
  Future<void> _optimistic(
    List<DoctorNotification> Function(List<DoctorNotification>) change,
    Future<void> Function() save,
    String failure, {
    String? success,
  }) async {
    final before = notifications;
    setState(() => notifications = change(notifications));
    _repo.unread.value = _unread;
    try {
      await save();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => notifications = before);
      _repo.unread.value = _unread;
      AppFeedback.error(context, e, title: failure);
      return;
    }
    if (success != null && mounted) AppFeedback.success(context, success);
  }

  void _setRead(DoctorNotification n, bool read) => _optimistic(
        (list) => [for (final x in list) x.id == n.id ? x.copyWith(isRead: read) : x],
        () => _repo.setRead(n.id, read: read),
        'Could not update the notification',
      );

  void _toggleReadStatus(DoctorNotification n) => _setRead(n, !n.isRead);

  void _deleteNotification(DoctorNotification n) => _optimistic(
        (list) => list.where((x) => x.id != n.id).toList(),
        () => _repo.delete(n.id),
        'Could not delete the notification',
        success: 'Notification deleted',
      );

  void _markAllAsRead() => _optimistic(
        (list) => [for (final x in list) x.copyWith(isRead: true)],
        _repo.markAllRead,
        'Could not mark them read',
        success: 'All notifications marked as read',
      );

  /// Where a notification's button goes: the order it is about, or the
  /// prescriptions a claim joins. A routed script may not be claimed yet, so
  /// a claim opens the list rather than one script that may not be in it.
  /// A compliance notice has nowhere in the app to go yet.
  (String, String)? _action(DoctorNotification n) {
    final orderId = n.data['orderId'];
    return switch (n.kind) {
      NotificationKind.order when orderId != null => (
          'View order',
          AppRoutes.pharmacyOrderDetail.replaceFirst(':orderId', '$orderId'),
        ),
      NotificationKind.claim => (
          'View prescriptions',
          AppRoutes.pharmacyPrescriptions,
        ),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Stack(
          children: [
            // ── Scrollable content ────────────────────────────────────────
            SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 220), // Space for fixed header
                    
                    // ── Notifications List ───────────────────────────────────────
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.only(top: 40),
                        child: Center(child: LogoLoader()),
                      )
                    else if (_error != null)
                      _buildError()
                    else if (filteredNotifications.isEmpty)
                      _buildEmptyState()
                    else
                      Column(
                        children: List.generate(
                          filteredNotifications.length,
                          (index) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _buildNotificationCard(
                              filteredNotifications[index],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // ── Fixed Header ──────────────────────────────────────────────
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                decoration: const BoxDecoration(
                  color: Color(0xFFE8F8F8),
                  border: Border(
                    bottom: BorderSide(color: Color(0xFFD1F5F5)),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFD1F5F5)),
                          ),
                          child: const Icon(
                            Icons.notifications_rounded,
                            color: Color(0xFF309CA3),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF309CA3),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '$_unread unread',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF1F2937),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        if (notifications.any((n) => !n.isRead))
                          GestureDetector(
                            onTap: _markAllAsRead,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFD1F5F5)),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.done_all_rounded, color: Color(0xFF309CA3), size: 16),
                                  SizedBox(width: 8),
                                  Text(
                                    'Mark all read',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF309CA3),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Notifications',
                      style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${filteredNotifications.length} notification${filteredNotifications.length == 1 ? '' : 's'}',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFF6B7280),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(child: _buildFilterChips()),
                        const SizedBox(width: 12),
                        PageSearchField(
                          key: const ValueKey('notifications-search'),
                          hint: 'Search notifications',
                          width: MediaQuery.sizeOf(context).width < 700
                              ? 170
                              : 260,
                          onChanged: (q) => setState(() => _query = q),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChips() {
    final filters = [
      ('all', 'All'),
      ('unread', 'Unread'),
      ('order', 'Orders'),
      ('claim', 'Claims'),
      ('compliance', 'Compliance'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFD1F5F5)),
        ),
        child: Row(
          children: filters.map((filter) {
            final isSelected = selectedFilter == filter.$1;
            return GestureDetector(
              onTap: () => setState(() => selectedFilter = filter.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF309CA3) : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  filter.$2,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : const Color(0xFF6B7280),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildNotificationCard(DoctorNotification notification) {
    final typeColor = _getNotificationTypeColor(notification);
    final typeIcon = _getNotificationTypeIcon(notification);
    final isExpanded = expandedNotificationId == notification.id;
    final action = _action(notification);

    return GestureDetector(
      onTap: () {
        setState(() {
          expandedNotificationId = isExpanded ? null : notification.id;
        });
        // Opening one reads it.
        if (!isExpanded && !notification.isRead) _setRead(notification, true);
      },
      child: Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(
          color: notification.isRead ? AppTheme.divider : typeColor.withValues(alpha: 0.3),
          width: 1.5,
        ),
        boxShadow: notification.isRead
            ? []
            : [
                BoxShadow(
                  color: typeColor.withValues(alpha: 0.1),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Title Row ────────────────────────────────────────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Type indicator
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: typeColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  ),
                  child: Icon(
                    typeIcon,
                    color: typeColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),

                // Title & Message
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              notification.title,
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: notification.isRead 
                                    ? FontWeight.w500 
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                          if (!notification.isRead)
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: typeColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        notification.message,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                        maxLines: isExpanded ? null : 2,
                        overflow: isExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedRotation(
                  turns: isExpanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppTheme.textSecondary),
                ),
                const SizedBox(width: 4),

                // Delete button
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'delete') {
                      _deleteNotification(notification);
                    } else if (value == 'toggle') {
                      _toggleReadStatus(notification);
                    }
                  },
                  itemBuilder: (BuildContext context) => [
                    PopupMenuItem<String>(
                      value: 'toggle',
                      child: Row(
                        children: [
                          Icon(
                            notification.isRead ? Icons.mail_outline : Icons.mail,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(notification.isRead ? 'Mark Unread' : 'Mark Read'),
                        ],
                      ),
                    ),
                    const PopupMenuItem<String>(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline, size: 18, color: AppTheme.error),
                          SizedBox(width: 8),
                          Text('Delete', style: TextStyle(color: AppTheme.error)),
                        ],
                      ),
                    ),
                  ],
                  icon: const Icon(Icons.more_vert, size: 20),
                ),
              ],
            ),

            // ── Timestamp & Actions ──────────────────────────────────────
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _formatTimestamp(notification.createdAt),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                    fontSize: 11,
                  ),
                ),
                if (action != null)
                  TextButton(
                    onPressed: () => context.go(action.$2),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF309CA3),
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 0),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      action.$1,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.notifications_none,
              size: 40,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _query.trim().isNotEmpty
                ? 'No notifications match "${_query.trim()}"'
                : 'No notifications yet',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            _query.trim().isNotEmpty
                ? 'Try other words, or clear the search.'
                : 'You are told here when a patient sends you an order, '
                    'cancels one or asks you to dispense a prescription.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppTheme.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Padding(
      padding: const EdgeInsets.only(top: 40),
      child: Center(
        child: Column(
          children: [
            const Icon(Icons.cloud_off, size: 40, color: AppTheme.textSecondary),
            const SizedBox(height: 12),
            Text(
              _error ?? 'Could not load your notifications',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: _load, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }

  Color _getNotificationTypeColor(DoctorNotification n) => switch (n.kind) {
        NotificationKind.order => n.data['status'] == 'cancelled'
            ? AppTheme.error
            : AppTheme.secondary,
        NotificationKind.compliance =>
          n.data['suspended'] == true ? AppTheme.error : AppTheme.warning,
        _ => AppTheme.primary,
      };

  IconData _getNotificationTypeIcon(DoctorNotification n) => switch (n.kind) {
        NotificationKind.order => n.data['status'] == 'cancelled'
            ? Icons.remove_shopping_cart_outlined
            : Icons.shopping_cart,
        NotificationKind.claim => Icons.medication,
        NotificationKind.compliance => Icons.verified_user_outlined,
        _ => Icons.info,
      };

  String _formatTimestamp(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);

    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else if (difference.inDays < 7) {
      return '${difference.inDays}d ago';
    } else {
      return '${timestamp.month}/${timestamp.day}/${timestamp.year}';
    }
  }
}
