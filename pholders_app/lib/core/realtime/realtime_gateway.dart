import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../shared/constants/app_constants.dart';

typedef RealtimeOrderEventCallback = void Function(
  String eventName,
  dynamic payload,
);

/// Thin wrapper around a Socket.IO client for realtime order events, and
/// for `notification:new`, which the server sends as each notification is
/// made.
///
/// The singleton serves an open order's page. The pharmacy's own feed, for
/// the bell and the order list, is a second one that lasts the session (see
/// createPharmacyLiveMiddleware).
class RealtimeGateway {
  RealtimeGateway({String? wsUrl}) : wsUrl = wsUrl ?? defaultWsUrl;

  static String get defaultWsUrl => AppConstants.realtimeBaseUrl;

  final String wsUrl;
  io.Socket? _socket;

  bool get isConnected => _socket?.connected ?? false;

  /// Opens the socket with the given JWT. Safe to call multiple times;
  /// the previous connection is torn down first.
  void connect(
    String token, {
    RealtimeOrderEventCallback? onOrderEvent,
    void Function(Map<String, dynamic> notification)? onNotification,
    void Function()? onReconnect,
  }) {
    disconnect();
    var hasConnected = false;
    _socket = io.io(
      wsUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .setAuth({'token': token})
          .build(),
    );
    for (final eventName in [
      'order:incoming',
      'order:updated',
      'order:cancelled',
      'order:dispensed',
    ]) {
      _socket!
          .on(eventName, (payload) => onOrderEvent?.call(eventName, payload));
    }
    _socket!.on('notification:new', (payload) {
      final notification = payload is Map ? payload['notification'] : null;
      if (notification is Map) {
        onNotification?.call(Map<String, dynamic>.from(notification));
      }
    });
    _socket!.on('connect', (_) {
      if (hasConnected) onReconnect?.call();
      hasConnected = true;
    });
    _socket!.connect();
  }

  void disconnect() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
  }
}
