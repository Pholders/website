import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/network/api_client.dart';

/// What a notification is about. Anything the backend adds later reads as
/// [other] rather than breaking the list.
enum NotificationKind {
  appointment,
  payment,
  prescription,
  review,
  order,

  /// A patient asked this pharmacy to dispense a prescription.
  claim,

  /// The pharmacy's compliance score changed, or it was suspended.
  compliance,
  other,
}

NotificationKind _kindFrom(Object? value) => switch (value?.toString()) {
      'appointment' => NotificationKind.appointment,
      'payment' => NotificationKind.payment,
      'prescription' => NotificationKind.prescription,
      'review' => NotificationKind.review,
      'order' => NotificationKind.order,
      'prescription_claim' => NotificationKind.claim,
      'compliance' => NotificationKind.compliance,
      _ => NotificationKind.other,
    };

/// One row of the doctor's inbox, from /users/doctor/notifications.
class DoctorNotification {
  const DoctorNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.message,
    required this.createdAt,
    required this.isRead,
    this.data = const {},
  });

  factory DoctorNotification.fromJson(Map<String, dynamic> json) {
    final data = json['data'];
    return DoctorNotification(
      id: int.tryParse('${json['id']}') ?? 0,
      kind: _kindFrom(json['type']),
      title: json['title']?.toString() ?? '',
      message: json['body']?.toString() ?? '',
      createdAt: DateTime.tryParse('${json['created_at']}')?.toLocal() ?? DateTime.now(),
      isRead: json['is_read'] == true,
      data: data is Map ? Map<String, dynamic>.from(data) : const {},
    );
  }

  final int id;
  final NotificationKind kind;
  final String title;
  final String message;
  final DateTime createdAt;
  final bool isRead;

  /// Ids the notification points at, such as appointmentId.
  final Map<String, dynamic> data;

  DoctorNotification copyWith({bool? isRead}) => DoctorNotification(
        id: id,
        kind: kind,
        title: title,
        message: message,
        createdAt: createdAt,
        isRead: isRead ?? this.isRead,
        data: data,
      );
}

/// The signed-in doctor's notifications.
///
/// [unread] is shared so the bell in the top bar and the page agree: the page
/// updates it as the doctor reads, and the bell listens.
///
/// The pharmacy's inbox has the same shape at another address, so
/// PharmacyNotificationsRepository is this with a different [path].
class DoctorNotificationsRepository {
  DoctorNotificationsRepository(this._api,
      {this.path = '/users/doctor/notifications'});

  final ApiClient _api;

  /// Where the inbox lives on the server.
  final String path;

  final ValueNotifier<int> unread = ValueNotifier(0);

  /// Notifications the server sends as they happen, over the socket, so an
  /// open inbox can show them without reloading.
  final _arrived = StreamController<DoctorNotification>.broadcast();
  Stream<DoctorNotification> get arrived => _arrived.stream;

  /// One that has just happened: counted on the bell, and handed to any
  /// open inbox.
  void receive(DoctorNotification notification) {
    if (!notification.isRead) unread.value = unread.value + 1;
    _arrived.add(notification);
  }

  // ApiClient hands back the response's `data` object itself.
  Future<List<DoctorNotification>> fetch({int limit = 100}) async {
    final data = await _api.get(
      path,
      queryParameters: {'limit': limit},
    );
    unread.value = int.tryParse('${data['unreadCount']}') ?? 0;
    final rows = data['notifications'];
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((e) => DoctorNotification.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Only the count, for the bell.
  Future<void> refreshUnread() async {
    final data = await _api.get(
      path,
      queryParameters: {'limit': 1},
    );
    unread.value = int.tryParse('${data['unreadCount']}') ?? 0;
  }

  Future<void> setRead(int id, {required bool read}) =>
      _api.patch('$path/$id/read', body: {'read': read});

  Future<void> markAllRead() =>
      _api.patch('$path/read-all');

  Future<void> delete(int id) =>
      _api.delete('$path/$id');
}
