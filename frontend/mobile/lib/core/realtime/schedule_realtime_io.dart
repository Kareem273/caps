import 'dart:async';
import 'dart:convert';
import 'dart:io';

typedef SlotEventCallback = void Function({
  required String courtId,
  required String date,
  required int fromHour,
  required int toHour,
  required String status,
  required int scheduleVersion,
});

/// SignalR JSON-protocol client over native dart:io WebSocket.
/// Connects using ?customerSession=... so customer booking screens receive live
/// court availability updates and recover via REST on reconnect or version gaps.
class ScheduleRealtimeService {
  static const _recordSeparator = '\x1e';

  ScheduleRealtimeService({
    required this.baseApiUrl,
    required this.customerSessionId,
    required this.onSlotChanged,
    required this.onReconcile,
  });

  final String baseApiUrl;
  final String customerSessionId;
  final SlotEventCallback onSlotChanged;
  final Future<void> Function() onReconcile;

  WebSocket? _socket;
  StreamSubscription? _sub;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  bool _disposed = false;
  int _retryAttempt = 0;
  int _invocationId = 1;
  String? _courtId;
  String? _date;
  final Map<String, int> _versions = {};

  void seedVersion(String courtId, String date, int version) {
    _versions['$courtId:$date'] = version;
  }

  Future<void> subscribeCourt(String courtId, String date) async {
    final prevCourt = _courtId;
    final prevDate = _date;
    _courtId = courtId;
    _date = date;

    if (_socket != null && _socket!.readyState == WebSocket.open) {
      if (prevCourt != null && prevDate != null && (prevCourt != courtId || prevDate != date)) {
        _sendInvocation('LeaveCourtRoom', [prevCourt, prevDate]);
      }
      _sendInvocation('JoinCourtRoom', [courtId, date]);
      return;
    }

    await _ensureConnected();
  }

  Future<void> _ensureConnected() async {
    if (_disposed || _socket != null || customerSessionId.length < 32) return;

    try {
      final apiIndex = baseApiUrl.lastIndexOf('/api');
      final httpHost = apiIndex >= 0 ? baseApiUrl.substring(0, apiIndex) : baseApiUrl;
      final wsHost = httpHost.replaceFirst(RegExp(r'^http'), 'ws');
      final uri = '$wsHost/hubs/schedule?customerSession=${Uri.encodeQueryComponent(customerSessionId)}';

      final socket = await WebSocket.connect(uri);
      if (_disposed) {
        await socket.close();
        return;
      }

      _socket = socket;
      _retryAttempt = 0;
      socket.add('${jsonEncode({'protocol': 'json', 'version': 1})}$_recordSeparator');

      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (_socket?.readyState == WebSocket.open) {
          _socket!.add('${jsonEncode({'type': 6})}$_recordSeparator');
        }
      });

      _sub = socket.listen(
        _onMessage,
        onDone: _handleDisconnect,
        onError: (_) => _handleDisconnect(),
        cancelOnError: true,
      );

      if (_courtId != null && _date != null) {
        _sendInvocation('JoinCourtRoom', [_courtId!, _date!]);
      }
      await onReconcile();
    } catch (_) {
      _handleDisconnect();
    }
  }

  void _onMessage(dynamic raw) {
    if (raw is! String) return;
    final frames = raw.split(_recordSeparator).where((f) => f.isNotEmpty);
    for (final frame in frames) {
      try {
        final decoded = jsonDecode(frame);
        if (decoded is Map && decoded['type'] == 1 && decoded['target'] == 'SlotStatusChanged') {
          final args = decoded['arguments'];
          if (args is List && args.isNotEmpty && args[0] is Map) {
            final payload = Map<String, dynamic>.from(args[0] as Map);
            _handleEvent(payload);
          }
        }
      } catch (_) {
        // Ignore handshake ack or malformed frames
      }
    }
  }

  void _handleEvent(Map<String, dynamic> payload) {
    final courtId = payload['courtId']?.toString() ?? '';
    final date = payload['date']?.toString() ?? '';
    final fromHour = (payload['fromHour'] as num?)?.toInt() ?? -1;
    final toHour = (payload['toHour'] as num?)?.toInt() ?? -1;
    final status = payload['status']?.toString() ?? 'Available';
    final version = (payload['scheduleVersion'] as num?)?.toInt() ?? 0;

    if (courtId.isEmpty || date.isEmpty || fromHour < 0 || toHour < fromHour) return;

    final key = '$courtId:$date';
    final prev = _versions[key];
    if (prev != null) {
      if (version <= prev) return;
      if (version > prev + 1) {
        _versions[key] = version;
        unawaited(onReconcile());
        return;
      }
    }

    _versions[key] = version;
    onSlotChanged(
      courtId: courtId,
      date: date,
      fromHour: fromHour,
      toHour: toHour,
      status: status,
      scheduleVersion: version,
    );
  }

  void _sendInvocation(String target, List<dynamic> args) {
    if (_socket?.readyState != WebSocket.open) return;
    _socket!.add(
      '${jsonEncode({'type': 1, 'invocationId': '${_invocationId++}', 'target': target, 'arguments': args})}$_recordSeparator',
    );
  }

  void _handleDisconnect() {
    _pingTimer?.cancel();
    _sub?.cancel();
    _socket = null;
    if (_disposed) return;

    final delaySeconds = (1 << _retryAttempt).clamp(1, 15);
    _retryAttempt++;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      unawaited(_ensureConnected());
    });
  }

  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    _sub?.cancel();
    _socket?.close();
    _socket = null;
  }
}

