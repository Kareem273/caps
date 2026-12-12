import 'package:geolocator/geolocator.dart';

typedef LatLngPoint = ({double lat, double lng});

/// Resolves the player's GPS location and sorts/measures distances to courts using their `locationUrl` coordinates.
class CourtLocationService {
  static LatLngPoint? _cachedPosition;
  static DateTime? _cachedAt;
  static const Duration _cacheTtl = Duration(minutes: 2);

  static final RegExp _coordPattern = RegExp(r'(-?\d{1,3}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)');

  /// Extracts latitude and longitude from Google Maps URLs (e.g. `?q=30.0587,31.3260` or `@30.0587,31.3260`).
  static LatLngPoint? parseCoordinates(String? locationUrl) {
    if (locationUrl == null || locationUrl.trim().isEmpty) return null;
    final raw = Uri.decodeFull(locationUrl.trim());
    final match = _coordPattern.firstMatch(raw);
    if (match == null) return null;

    final lat = double.tryParse(match.group(1) ?? '');
    final lng = double.tryParse(match.group(2) ?? '');
    if (lat == null || lng == null) return null;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
    return (lat: lat, lng: lng);
  }

  /// Returns cached GPS coordinates if fresh, or requests location permission and reads the current position.
  static Future<LatLngPoint?> getCurrentPosition({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedPosition != null &&
        _cachedAt != null &&
        DateTime.now().difference(_cachedAt!) < _cacheTtl) {
      return _cachedPosition;
    }

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return _cachedPosition;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return _cachedPosition;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 6),
        ),
      );
      _cachedPosition = (lat: pos.latitude, lng: pos.longitude);
      _cachedAt = DateTime.now();
      return _cachedPosition;
    } catch (_) {
      return _cachedPosition;
    }
  }

  /// Returns distance in kilometers from [userPos] to [court], or `null` if coordinates are unavailable.
  static double? distanceKmToCourt(dynamic court, LatLngPoint? userPos) {
    if (userPos == null || court is! Map) return null;
    final coords = parseCoordinates(court['locationUrl']?.toString());
    if (coords == null) return null;
    return Geolocator.distanceBetween(
          userPos.lat,
          userPos.lng,
          coords.lat,
          coords.lng,
        ) /
        1000.0;
  }

  /// Filters courts by [query] (matching name or place) and sorts nearest-first when [sortByNearest] is true.
  static List<dynamic> filterAndSortCourts(
    List<dynamic> courts, {
    String query = '',
    LatLngPoint? userPos,
    bool sortByNearest = true,
  }) {
    final q = query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? List<dynamic>.from(courts)
        : courts.where((court) {
            if (court is! Map) return false;
            final name = (court['Name'] ?? court['name'] ?? '').toString().toLowerCase();
            final place = (court['palce'] ?? court['place'] ?? '').toString().toLowerCase();
            return name.contains(q) || place.contains(q);
          }).toList();

    if (sortByNearest && userPos != null) {
      filtered.sort((a, b) {
        final da = distanceKmToCourt(a, userPos);
        final db = distanceKmToCourt(b, userPos);
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return da.compareTo(db);
      });
    }

    return filtered;
  }

  /// Formats distance in meters (`< 1 km`) or kilometers (`>= 1 km`).
  static String formatDistance(double km, {required bool isAr}) {
    if (km < 1.0) {
      final meters = (km * 1000).round();
      return isAr ? '$meters م' : '$meters m';
    }
    final formatted = km >= 10 ? km.toStringAsFixed(0) : km.toStringAsFixed(1);
    return isAr ? '$formatted كم' : '$formatted km';
  }
}
