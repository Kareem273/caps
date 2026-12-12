import 'dart:async';

typedef SlotEventCallback = void Function({
  required String courtId,
  required String date,
  required int fromHour,
  required int toHour,
  required String status,
  required int scheduleVersion,
});

class ScheduleRealtimeService {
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

  void seedVersion(String courtId, String date, int version) {}
  Future<void> subscribeCourt(String courtId, String date) async {}
  void dispose() {}
}

