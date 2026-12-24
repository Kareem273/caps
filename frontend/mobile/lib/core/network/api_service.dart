import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiService {
  static String? _adminToken;
  static String? _customerToken;
  static const _customerSessionHeader = 'X-Customer-Session';
  static const Duration _defaultTimeout = Duration(seconds: 30);

  static void setCustomerToken(String? token) {
    final normalized = (token != null && token.trim().isNotEmpty) ? token.trim() : null;
    if (normalized != _customerToken) {
      _customerToken = normalized;
      clearReservationsCache();
      clearTournamentsCache();
      clearOpenMatchesCache();
    }
  }

  static String? get customerToken => _customerToken;

  // In-memory caches with TTL and in-flight request deduplication
  static final Map<String, _CacheEntry<List<dynamic>>> _courtsCache = {};
  static final Map<String, Future<List<dynamic>>> _inFlightCourts = {};

  static final Map<String, _CacheEntry<List<dynamic>>> _reservationsCache = {};
  static final Map<String, Future<List<dynamic>>> _inFlightReservations = {};

  static final Map<String, _CacheEntry<List<dynamic>>> _tournamentsCache = {};
  static final Map<String, Future<List<dynamic>>> _inFlightTournaments = {};
  static final Map<String, _CacheEntry<Map<String, dynamic>>> _tournamentByIdCache = {};

  static final Map<String, _CacheEntry<List<dynamic>>> _openMatchesCache = {};
  static final Map<String, Future<List<dynamic>>> _inFlightOpenMatches = {};

  static void clearCourtsCache() {
    _courtsCache.clear();
    _inFlightCourts.clear();
  }

  static void clearReservationsCache() {
    _reservationsCache.clear();
    _inFlightReservations.clear();
  }

  static void clearTournamentsCache() {
    _tournamentsCache.clear();
    _inFlightTournaments.clear();
    _tournamentByIdCache.clear();
  }

  static void clearOpenMatchesCache() {
    _openMatchesCache.clear();
    _inFlightOpenMatches.clear();
  }

  static List<dynamic>? peekOpenMatchesCache({String? sportType}) {
    final sportKey = (sportType == null || sportType.trim().isEmpty || sportType == 'All')
        ? 'All'
        : sportType.trim();
    final cacheKey = '$sportKey|${_customerToken ?? ''}';
    final cached = _openMatchesCache[cacheKey];
    return (cached != null && !cached.isExpired) ? cached.data : null;
  }

  static List<dynamic>? peekCourtsCache({String? sportType}) {
    final cacheKey = (sportType ?? '').trim().toLowerCase();
    final cached = _courtsCache[cacheKey];
    return (cached != null && !cached.isExpired) ? cached.data : null;
  }

  static List<dynamic>? peekReservationsCache(String customerSessionId) {
    final cacheKey = '$customerSessionId|${_customerToken ?? ''}';
    final cached = _reservationsCache[cacheKey];
    return (cached != null && !cached.isExpired) ? cached.data : null;
  }

  static List<dynamic>? peekTournamentsCache({String? sportType}) {
    final sportKey = (sportType == null || sportType.trim().isEmpty || sportType == 'All')
        ? 'All'
        : sportType.trim();
    final cacheKey = '$sportKey|${_customerToken ?? ''}';
    final cached = _tournamentsCache[cacheKey];
    return (cached != null && !cached.isExpired) ? cached.data : null;
  }

  static String get baseUrl {
    const fromEnv = String.fromEnvironment('API_BASE_URL', defaultValue: '');
    if (fromEnv.isNotEmpty) return fromEnv.trim();

    if (kReleaseMode) {
      return 'https://yallamatchapi.tryasp.net/api';
    }

    if (kIsWeb) {
      return 'http://localhost:5000/api';
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:5000/api';
    }

    return 'http://127.0.0.1:5000/api';
  }

  static Uri _uri(String path) {
    final normalizedBase = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$normalizedBase$normalizedPath');
  }

  static Map<String, String> get _jsonHeaders => {
        'Content-Type': 'application/json',
        if (_adminToken != null) 'Authorization': 'Bearer $_adminToken',
      };

  static String mediaUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri != null && uri.hasScheme) return value;

    final apiIndex = baseUrl.lastIndexOf('/api');
    final host = apiIndex >= 0 ? baseUrl.substring(0, apiIndex) : baseUrl;
    return '$host${value.startsWith('/') ? value : '/$value'}';
  }

  static String courtImageUrl(String courtId) {
    final normalizedBase = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    return '$normalizedBase/courts/$courtId/image';
  }

  static Future<Map<String, dynamic>> getAppVersion() async {
    final res = await http.get(_uri('/app-version')).timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to check app version (${res.statusCode})');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<List<dynamic>> getCourts({String? sportType, bool forceRefresh = false}) async {
    final cacheKey = (sportType ?? '').trim().toLowerCase();

    if (!forceRefresh) {
      final cached = _courtsCache[cacheKey];
      if (cached != null && !cached.isExpired) {
        return cached.data;
      }
      if (_inFlightCourts.containsKey(cacheKey)) {
        return await _inFlightCourts[cacheKey]!;
      }
    }

    final future = _fetchCourts(sportType, cacheKey);
    _inFlightCourts[cacheKey] = future;

    try {
      return await future;
    } finally {
      _inFlightCourts.remove(cacheKey);
    }
  }

  static Future<List<dynamic>> _fetchCourts(String? sportType, String cacheKey) async {
    try {
      final query = sportType == null || sportType.trim().isEmpty
          ? ''
          : '?sportType=${Uri.encodeQueryComponent(sportType.trim())}';
      final res = await http.get(_uri('/courts$query')).timeout(_defaultTimeout);
      if (res.statusCode != 200) return [];
      final decoded = jsonDecode(res.body);
      final list = decoded is List ? decoded : [];
      if (list.isNotEmpty) {
        _courtsCache[cacheKey] = _CacheEntry(list, DateTime.now().add(const Duration(minutes: 5)));
      }
      return list;
    } catch (_) {
      // Fallback to expired cache if available during offline/network glitch
      final stale = _courtsCache[cacheKey];
      if (stale != null) return stale.data;
      return [];
    }
  }

  static Map<String, String> _customerHeaders(String customerSessionId) => {
        if (customerSessionId.isNotEmpty) _customerSessionHeader: customerSessionId,
        if (_customerToken != null && _customerToken!.isNotEmpty) 'Authorization': 'Bearer $_customerToken',
      };

  static Future<Map<String, dynamic>> registerCustomer({
    required String name,
    required String phone,
    required String email,
    required String password,
    String? gender,
    String? customerSessionId,
  }) async {
    final res = await http
        .post(
          _uri('/auth/customer/register'),
          headers: {
            'Content-Type': 'application/json',
            if (customerSessionId != null && customerSessionId.isNotEmpty) _customerSessionHeader: customerSessionId,
          },
          body: jsonEncode({
            'name': name.trim(),
            'phone': phone.trim(),
            'email': email.trim(),
            'password': password,
            if (gender != null && gender.isNotEmpty) 'gender': gender,
          }),
        )
        .timeout(_defaultTimeout);

    final decoded = res.body.isNotEmpty ? jsonDecode(res.body) : {};
    if (res.statusCode != 200 && res.statusCode != 201) {
      final msg = decoded is Map<String, dynamic>
          ? (decoded['message']?.toString() ?? decoded['error']?.toString() ?? 'Registration failed')
          : 'Registration failed';
      throw Exception(msg);
    }

    final data = decoded as Map<String, dynamic>;
    setCustomerToken(data['token']?.toString());
    return data;
  }

  static Future<Map<String, dynamic>> loginCustomer({
    required String email,
    required String password,
    String? customerSessionId,
  }) async {
    final res = await http
        .post(
          _uri('/auth/customer/login'),
          headers: {
            'Content-Type': 'application/json',
            if (customerSessionId != null && customerSessionId.isNotEmpty) _customerSessionHeader: customerSessionId,
          },
          body: jsonEncode({
            'email': email.trim(),
            'password': password,
          }),
        )
        .timeout(_defaultTimeout);

    final decoded = res.body.isNotEmpty ? jsonDecode(res.body) : {};
    if (res.statusCode != 200) {
      final msg = decoded is Map<String, dynamic>
          ? (decoded['message']?.toString() ?? decoded['error']?.toString() ?? 'Invalid credentials')
          : 'Invalid credentials';
      throw Exception(msg);
    }

    final data = decoded as Map<String, dynamic>;
    setCustomerToken(data['token']?.toString());
    return data;
  }

  static Future<List<dynamic>> getReservations({
    required String customerSessionId,
    bool forceRefresh = false,
  }) async {
    final cacheKey = '$customerSessionId|${_customerToken ?? ''}';
    if (!forceRefresh) {
      final cached = _reservationsCache[cacheKey];
      if (cached != null && !cached.isExpired) {
        return cached.data;
      }
      if (_inFlightReservations.containsKey(cacheKey)) {
        return await _inFlightReservations[cacheKey]!;
      }
    }

    final future = _fetchReservations(customerSessionId, cacheKey);
    _inFlightReservations[cacheKey] = future;
    try {
      return await future;
    } finally {
      _inFlightReservations.remove(cacheKey);
    }
  }

  static Future<List<dynamic>> _fetchReservations(String customerSessionId, String cacheKey) async {
    try {
      final res = await http.get(
        _uri('/reservations/mine'),
        headers: _customerHeaders(customerSessionId),
      ).timeout(_defaultTimeout);
      if (res.statusCode != 200) return [];
      final decoded = jsonDecode(res.body);
      final list = decoded is List ? decoded : [];
      _reservationsCache[cacheKey] = _CacheEntry(list, DateTime.now().add(const Duration(minutes: 2)));
      return list;
    } catch (_) {
      final stale = _reservationsCache[cacheKey];
      if (stale != null) return stale.data;
      return [];
    }
  }

  static Future<List<dynamic>> getCourtSlots({
    required String courtId,
    required String date,
  }) async {
    try {
      final res = await http.get(_uri('/courts/$courtId/slots?date=$date')).timeout(_defaultTimeout);
      if (res.statusCode != 200) return [];
      final decoded = jsonDecode(res.body);
      return decoded is List ? decoded : [];
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> createReservation({
    required String courtId,
    required String customerSessionId,
    required String date,
    required int from,
    required int to,
    String? customerName,
    String? customerPhone,
    bool isRecorded = false,
  }) async {
    final res = await http
        .post(
          _uri('/reservations'),
          headers: {
            'Content-Type': 'application/json',
            ..._customerHeaders(customerSessionId),
          },
          body: jsonEncode({
            'courtId': courtId,
            'customerName': customerName,
            'customerPhone': customerPhone,
            'date': date,
            'fromHour': from,
            'toHour': to,
            'isRecorded': isRecorded,
          }),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode != 201 && res.statusCode != 200) {
      String message;
      switch (res.statusCode) {
        case 401:
          message = 'Your session has expired. Return to the home screen and try again.';
          break;
        case 409:
          message = 'This time is no longer available. Please choose another hour.';
          break;
        case 429:
          message = 'Too many booking attempts. Please wait one minute and try again.';
          break;
        default:
          message = 'Could not create the reservation (code ${res.statusCode}).';
      }
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is String && decoded.trim().isNotEmpty) {
          message = decoded;
        } else if (decoded is Map<String, dynamic>) {
          message = decoded['message']?.toString() ?? decoded['error']?.toString() ?? message;
        }
      } catch (_) {}
      throw Exception(message);
    }
    clearReservationsCache();
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> updateReservationCustomer({
    required String reservationId,
    required String customerSessionId,
    String? customerName,
    String? customerPhone,
  }) async {
    final res = await http.post(
      _uri('/reservations/$reservationId/customer'),
      headers: {
        'Content-Type': 'application/json',
        ..._customerHeaders(customerSessionId),
      },
      body: jsonEncode({
        'customerName': customerName,
        'customerPhone': customerPhone,
      }),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      String message = 'Failed to save customer details';
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) {
          message = decoded['message']?.toString() ?? decoded['error']?.toString() ?? message;
        } else if (decoded is String && decoded.isNotEmpty) {
          message = decoded;
        }
      } catch (_) {}
      throw Exception(message);
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> uploadPaymentScreenshot({
    required String reservationId,
    required String customerSessionId,
    required String fileName,
    String? path,
    Uint8List? bytes,
  }) async {
    final uri = _uri('/reservations/$reservationId/payment-confirmation');
    if (bytes != null && bytes.isNotEmpty) {
      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll(_customerHeaders(customerSessionId));
      request.files.add(http.MultipartFile.fromBytes('screenshot', bytes, filename: fileName.isNotEmpty ? fileName : 'payment-confirmation.png'));
      final streamed = await request.send();
      final res = await http.Response.fromStream(streamed);
      if (res.statusCode != 200 && res.statusCode != 201) {
        String message = 'Failed to upload screenshot';
        try {
          final decoded = jsonDecode(res.body);
          if (decoded is Map<String, dynamic>) {
            message = decoded['message']?.toString() ?? decoded['error']?.toString() ?? message;
          } else if (decoded is String && decoded.isNotEmpty) {
            message = decoded;
          }
        } catch (_) {}
        throw Exception(message);
      }
      clearReservationsCache();
      return jsonDecode(res.body) as Map<String, dynamic>;
    }

    if (path != null && path.isNotEmpty) {
      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll(_customerHeaders(customerSessionId));
      request.files.add(await http.MultipartFile.fromPath('screenshot', path, filename: fileName.isNotEmpty ? fileName : 'payment-confirmation.png'));
      final streamed = await request.send();
      final res = await http.Response.fromStream(streamed);
      if (res.statusCode != 200 && res.statusCode != 201) {
        String message = 'Failed to upload screenshot';
        try {
          final decoded = jsonDecode(res.body);
          if (decoded is Map<String, dynamic>) {
            message = decoded['message']?.toString() ?? decoded['error']?.toString() ?? message;
          } else if (decoded is String && decoded.isNotEmpty) {
            message = decoded;
          }
        } catch (_) {}
        throw Exception(message);
      }
      clearReservationsCache();
      return jsonDecode(res.body) as Map<String, dynamic>;
    }

    throw Exception('No screenshot selected');
  }

  static Future<Map<String, dynamic>> adminLogin(String email, String password) async {
    try {
      final res = await http.post(
        _uri('/auth/admin/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email.trim(), 'password': password}),
      );

      if (res.statusCode != 200) {
        String message = 'Invalid admin credentials';
        try {
          final decoded = jsonDecode(res.body);
          if (decoded is Map<String, dynamic>) {
            message = decoded['message']?.toString() ?? decoded['error']?.toString() ?? message;
          } else if (decoded is String && decoded.isNotEmpty) {
            message = decoded;
          }
        } catch (_) {}
        throw Exception(message);
      }

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      _adminToken = data['token']?.toString() ?? data['Token']?.toString();
      return data;
    } catch (e) {
      if (e is Exception) {
        rethrow;
      }
      throw Exception('Unable to connect to the server. Ensure the backend is running and the URL is correct.');
    }
  }

  static Future<Map<String, dynamic>> createCourt({
    required String name,
    required String place,
    required double price,
    required String locationUrl,
    required String paymentPhone,
    String sportType = 'Football',
    String? ownerId,
    String? imagePath,
    Uint8List? imageBytes,
    String? imageFileName,
  }) async {
    final hasImageFile = (imagePath != null && imagePath.isNotEmpty) || (imageBytes != null && imageBytes.isNotEmpty);
    if (hasImageFile) {
      final request = http.MultipartRequest('POST', _uri('/courts/image'));
      request.headers.addAll({
        if (_adminToken != null) 'Authorization': 'Bearer $_adminToken',
      });
      request.fields.addAll({
        'name': name,
        'place': place,
        'price': price.toString(),
        'locationUrl': locationUrl,
        'paymentPhone': paymentPhone,
        'sportType': sportType,
        if (ownerId?.isNotEmpty == true) 'ownerId': ownerId!,
      });

      final fallbackName = (imageFileName?.trim().isNotEmpty ?? false)
          ? imageFileName!.trim()
          : 'court-image.png';

      if (imageBytes != null && imageBytes.isNotEmpty) {
        request.files.add(http.MultipartFile.fromBytes('image', imageBytes, filename: fallbackName));
      } else if (imagePath != null && imagePath.isNotEmpty) {
        request.files.add(await http.MultipartFile.fromPath('image', imagePath, filename: fallbackName));
      } else {
        throw Exception('Please choose an image file');
      }

      final response = await http.Response.fromStream(await request.send());
      if (response.statusCode != 201 && response.statusCode != 200) {
        String message = 'Failed to create court (${response.statusCode})';
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic>) {
            message = decoded['message']?.toString() ?? decoded['error']?.toString() ?? message;
          } else if (decoded is String && decoded.isNotEmpty) {
            message = decoded;
          }
        } catch (_) {}
        throw Exception(message);
      }
      clearCourtsCache();
      return jsonDecode(response.body) as Map<String, dynamic>;
    }

    final res = await http.post(
      _uri('/courts'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'name': name,
        'place': place,
        'price': price,
        'locationUrl': locationUrl,
        'paymentPhone': paymentPhone,
        'sportType': sportType,
        'ownerId': ownerId?.isEmpty == true ? null : ownerId,
      }),
    );
    if (res.statusCode != 201 && res.statusCode != 200) {
      String message = 'Failed to create court';
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) {
          message = decoded['message']?.toString() ?? decoded['error']?.toString() ?? message;
        } else if (decoded is String && decoded.isNotEmpty) {
          message = decoded;
        }
      } catch (_) {}
      throw Exception(message);
    }
    clearCourtsCache();
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> approvePayment(String reservationId) async {
    final res = await http.post(_uri('/admin/reservations/$reservationId/approve-payment'), headers: _jsonHeaders);
    if (res.statusCode != 200) throw Exception('Failed to approve payment');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<void> rejectPayment(String reservationId, {String? reason}) async {
    final res = await http.post(
      _uri('/admin/reservations/$reservationId/reject-payment'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'reason': reason ?? 'Rejected by admin'}),
    );
    if (res.statusCode != 204 && res.statusCode != 200) {
      throw Exception('Failed to reject payment');
    }
  }

  static Future<Map<String, dynamic>> cancelReservation(String reservationId, {String? reason}) async {
    final res = await http.post(
      _uri('/admin/reservations/$reservationId/cancel'),
      headers: _jsonHeaders,
      body: jsonEncode({'reason': reason ?? 'Cancelled by admin because payment was not received.'}),
    );
    if (res.statusCode != 200) throw Exception('Failed to cancel reservation');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> validateQr(String qrToken) async {
    final res = await http.post(
      _uri('/admin/qr/validate'),
      headers: _jsonHeaders,
      body: jsonEncode({'qrToken': qrToken}),
    );
    if (res.statusCode != 200) throw Exception('QR code is invalid');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> checkIn(String qrToken) async {
    final res = await http.post(
      _uri('/admin/qr/check-in'),
      headers: _jsonHeaders,
      body: jsonEncode({'qrToken': qrToken}),
    );
    if (res.statusCode != 200) throw Exception('Failed to check in reservation');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> trackReservation(String trackingCode) async {
    final res = await http.get(_uri('/tracking/$trackingCode'));
    if (res.statusCode != 200) throw Exception('Tracking code not found');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> requestRefundByTrackingCode({
    required String trackingCode,
    String? reason,
  }) async {
    final res = await http.post(
      _uri('/tracking/$trackingCode/refund'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'reason': reason ?? 'Refunded before the booking start time.'}),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      String message;
      final body = res.body.trim();
      switch (res.statusCode) {
        case 404:
          message = 'لا يوجد حجز بهذا رمز التتبع أو لا يمكن طلب الريفاند الآن.';
          break;
        case 409:
          message = 'لا يمكن تنفيذ الريفاند. قد يكون الحجز مدفوعًا أو تم طلبه مسبقًا.';
          break;
        case 400:
          message = 'طلب الريفاند غير صالح. تأكد من البيانات وحاول مرة أخرى.';
          break;
        default:
          message = 'فشل طلب الريفاند (رمز الحالة ${res.statusCode}).';
      }
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          message = decoded['message']?.toString() ?? decoded['error']?.toString() ?? message;
        } else if (decoded is String && decoded.isNotEmpty) {
          message = decoded;
        }
      } catch (_) {
        if (body.isNotEmpty) {
          message = body;
        }
      }
      throw Exception(message);
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> requestRefund({
    required String reservationId,
    String? reason,
  }) async {
    final res = await http.post(
      _uri('/admin/reservations/$reservationId/refund'),
      headers: _jsonHeaders,
      body: jsonEncode({'reason': reason ?? 'Refunded before the booking start time.'}),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      String message = 'Failed to request refund';
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) {
          message = decoded['message']?.toString() ?? decoded['error']?.toString() ?? message;
        } else if (decoded is String && decoded.isNotEmpty) {
          message = decoded;
        }
      } catch (_) {}
      throw Exception(message);
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<void> blockCourtSlot({
    required String courtId,
    required String date,
    required int hour,
    String? reason,
  }) async {
    final res = await http.post(
      _uri('/admin/courts/$courtId/slots/block'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'date': date,
        'fromHour': hour,
        'toHour': hour,
        'reason': reason,
      }),
    );
    if (res.statusCode != 201 && res.statusCode != 200) throw Exception('Failed to block slot');
  }

  static Future<void> unblockCourtSlot({
    required String courtId,
    required String date,
    required int hour,
  }) async {
    final res = await http.delete(
      _uri('/admin/courts/$courtId/slots/block?date=$date&hour=$hour'),
      headers: _jsonHeaders,
    );
    if (res.statusCode != 204 && res.statusCode != 200) throw Exception('Failed to unblock slot');
  }

  static Future<Map<String, dynamic>> createOfflineReservation({
    required String courtId,
    required String date,
    required int hour,
    String? customerName,
    String? customerPhone,
  }) async {
    final res = await http.post(
      _uri('/admin/reservations/offline'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'courtId': courtId,
        'date': date,
        'fromHour': hour,
        'toHour': hour,
        'customerName': customerName,
        'customerPhone': customerPhone,
      }),
    );
    if (res.statusCode != 201 && res.statusCode != 200) throw Exception('Failed to create offline reservation');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<List<dynamic>> getTournaments({
    String? sportType,
    required String customerSessionId,
    bool forceRefresh = false,
  }) async {
    final sportKey = (sportType == null || sportType.trim().isEmpty || sportType == 'All')
        ? 'All'
        : sportType.trim();
    final cacheKey = '$sportKey|${_customerToken ?? ''}';

    if (!forceRefresh) {
      final cached = _tournamentsCache[cacheKey];
      if (cached != null && !cached.isExpired) {
        return cached.data;
      }
      if (_inFlightTournaments.containsKey(cacheKey)) {
        return await _inFlightTournaments[cacheKey]!;
      }
    }

    final future = _fetchTournaments(sportKey, customerSessionId, cacheKey);
    _inFlightTournaments[cacheKey] = future;
    try {
      return await future;
    } finally {
      _inFlightTournaments.remove(cacheKey);
    }
  }

  static Future<List<dynamic>> _fetchTournaments(
    String sportKey,
    String customerSessionId,
    String cacheKey,
  ) async {
    final query = sportKey != 'All' ? '?sportType=${Uri.encodeQueryComponent(sportKey)}' : '';
    final res = await http
        .get(
          _uri('/tournaments$query'),
          headers: _customerHeaders(customerSessionId),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode != 200) {
      final stale = _tournamentsCache[cacheKey];
      if (stale != null) return stale.data;
      throw Exception('Failed to load tournaments (code ${res.statusCode})');
    }
    final decoded = jsonDecode(res.body);
    final list = decoded is List ? decoded : [];
    _tournamentsCache[cacheKey] = _CacheEntry(list, DateTime.now().add(const Duration(minutes: 2)));
    return list;
  }

  static Future<Map<String, dynamic>> getTournamentById({
    required String tournamentId,
    required String customerSessionId,
    bool forceRefresh = false,
  }) async {
    final cacheKey = '$tournamentId|${_customerToken ?? ''}';
    if (!forceRefresh) {
      final cached = _tournamentByIdCache[cacheKey];
      if (cached != null && !cached.isExpired) {
        return cached.data;
      }
    }

    final res = await http
        .get(
          _uri('/tournaments/$tournamentId'),
          headers: _customerHeaders(customerSessionId),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode != 200) {
      final stale = _tournamentByIdCache[cacheKey];
      if (stale != null) return stale.data;
      throw Exception(_extractError(res.body, 'Could not load tournament details'));
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    _tournamentByIdCache[cacheKey] = _CacheEntry(data, DateTime.now().add(const Duration(minutes: 1)));
    return data;
  }

  static Future<Map<String, dynamic>> createFriendlyTournament({
    required String courtId,
    required String customerSessionId,
    required String title,
    required String format,
    required String level,
    required String matchDays,
    required String schedulingMode,
    required int durationDays,
    required String date,
    required int fromHour,
    required int toHour,
    required int maxTeams,
    String? teamName,
    String? captainName,
    String? captainPhone,
    List<Map<String, dynamic>>? matches,
  }) async {
    final res = await http
        .post(
          _uri('/tournaments'),
          headers: {
            'Content-Type': 'application/json',
            ..._customerHeaders(customerSessionId),
          },
          body: jsonEncode({
            'courtId': courtId,
            'title': title,
            'format': format,
            'level': level,
            'matchDays': matchDays,
            'schedulingMode': schedulingMode,
            'durationDays': durationDays,
            'date': date,
            'fromHour': fromHour,
            'toHour': toHour,
            'maxTeams': maxTeams,
            'teamName': teamName,
            'captainName': captainName,
            'captainPhone': captainPhone,
            'matches': matches,
          }),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw Exception(_extractError(res.body, 'You must have a player account to create a tournament.'));
    }
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception(_extractError(res.body, 'Could not create competition'));
    }
    clearTournamentsCache();
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> joinFriendlyTournament({
    required String tournamentId,
    required String customerSessionId,
    required String teamName,
    String? captainName,
    String? captainPhone,
  }) async {
    final res = await http
        .post(
          _uri('/tournaments/$tournamentId/join'),
          headers: {
            'Content-Type': 'application/json',
            ..._customerHeaders(customerSessionId),
          },
          body: jsonEncode({
            'teamName': teamName,
            'captainName': captainName,
            'captainPhone': captainPhone,
          }),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception(_extractError(res.body, 'Could not join competition'));
    }
    clearTournamentsCache();
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> uploadTournamentTeamScreenshot({
    required String tournamentId,
    required String teamId,
    required String customerSessionId,
    required String fileName,
    String? path,
    Uint8List? bytes,
  }) async {
    final uri = _uri('/tournaments/$tournamentId/teams/$teamId/payment-screenshot');
    final request = http.MultipartRequest('POST', uri);
    request.headers.addAll(_customerHeaders(customerSessionId));
    final safeName = fileName.isNotEmpty ? fileName : 'payment-confirmation.png';
    if (bytes != null && bytes.isNotEmpty) {
      request.files.add(http.MultipartFile.fromBytes('screenshot', bytes, filename: safeName));
    } else if (path != null && path.isNotEmpty) {
      request.files.add(await http.MultipartFile.fromPath('screenshot', path, filename: safeName));
    } else {
      throw Exception('No image file selected.');
    }
    final streamed = await request.send();
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception(_extractError(res.body, 'Failed to upload screenshot'));
    }
    clearTournamentsCache();
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> uploadTournamentActivationScreenshot({
    required String tournamentId,
    required String customerSessionId,
    required String fileName,
    String? path,
    Uint8List? bytes,
  }) async {
    final uri = _uri('/tournaments/$tournamentId/activation-screenshot');
    final request = http.MultipartRequest('POST', uri);
    request.headers.addAll(_customerHeaders(customerSessionId));
    final safeName = fileName.isNotEmpty ? fileName : 'activation-receipt.png';
    if (bytes != null && bytes.isNotEmpty) {
      request.files.add(http.MultipartFile.fromBytes('screenshot', bytes, filename: safeName));
    } else if (path != null && path.isNotEmpty) {
      request.files.add(await http.MultipartFile.fromPath('screenshot', path, filename: safeName));
    } else {
      throw Exception('No image file selected.');
    }
    final streamed = await request.send();
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception(_extractError(res.body, 'Failed to upload activation receipt'));
    }
    clearTournamentsCache();
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<void> withdrawTournamentTeam({
    required String tournamentId,
    required String teamId,
    required String customerSessionId,
  }) async {
    final res = await http
        .delete(
          _uri('/tournaments/$tournamentId/teams/$teamId'),
          headers: _customerHeaders(customerSessionId),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode != 204 && res.statusCode != 200) {
      throw Exception(_extractError(res.body, 'Could not withdraw team'));
    }
    clearTournamentsCache();
  }

  static Future<Map<String, dynamic>> upsertTournamentMatch({
    required String tournamentId,
    required String customerSessionId,
    String? matchId,
    required int roundNumber,
    required String matchLabel,
    required String homeTeamName,
    required String awayTeamName,
    required String date,
    required int fromHour,
    required int toHour,
    bool isScheduled = true,
  }) async {
    final res = await http
        .post(
          _uri('/tournaments/$tournamentId/matches'),
          headers: {
            'Content-Type': 'application/json',
            ..._customerHeaders(customerSessionId),
          },
          body: jsonEncode({
            'matchId': matchId,
            'roundNumber': roundNumber,
            'matchLabel': matchLabel,
            'homeTeamName': homeTeamName,
            'awayTeamName': awayTeamName,
            'date': date,
            'fromHour': fromHour,
            'toHour': toHour,
            'isScheduled': isScheduled,
          }),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception(_extractError(res.body, 'Could not save match schedule'));
    }
    clearTournamentsCache();
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> generateTournamentFixtures({
    required String tournamentId,
    required String customerSessionId,
  }) async {
    final res = await http
        .post(
          _uri('/tournaments/$tournamentId/matches/generate'),
          headers: _customerHeaders(customerSessionId),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception(_extractError(res.body, 'Could not generate fixtures'));
    }
    clearTournamentsCache();
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<List<dynamic>> getOpenMatches({
    String? sportType,
    required String customerSessionId,
    bool forceRefresh = false,
  }) async {
    final sportKey = (sportType == null || sportType.trim().isEmpty || sportType == 'All')
        ? 'All'
        : sportType.trim();
    final cacheKey = '$sportKey|${_customerToken ?? ''}';

    if (!forceRefresh) {
      final cached = _openMatchesCache[cacheKey];
      if (cached != null && !cached.isExpired) {
        return cached.data;
      }
      if (_inFlightOpenMatches.containsKey(cacheKey)) {
        return await _inFlightOpenMatches[cacheKey]!;
      }
    }

    final future = _fetchOpenMatches(sportKey, customerSessionId, cacheKey);
    _inFlightOpenMatches[cacheKey] = future;
    try {
      return await future;
    } finally {
      _inFlightOpenMatches.remove(cacheKey);
    }
  }

  static Future<List<dynamic>> _fetchOpenMatches(
    String sportKey,
    String customerSessionId,
    String cacheKey,
  ) async {
    final query = sportKey != 'All' ? '?sportType=${Uri.encodeQueryComponent(sportKey)}' : '';
    final res = await http
        .get(
          _uri('/open-matches$query'),
          headers: _customerHeaders(customerSessionId),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode != 200) {
      final stale = _openMatchesCache[cacheKey];
      if (stale != null) return stale.data;
      throw Exception('Failed to load open matches (code ${res.statusCode})');
    }
    final decoded = jsonDecode(res.body);
    final list = decoded is List ? decoded : [];
    _openMatchesCache[cacheKey] = _CacheEntry(list, DateTime.now().add(const Duration(minutes: 2)));
    return list;
  }

  static Future<Map<String, dynamic>> createOpenMatch({
    required String courtId,
    required String customerSessionId,
    required String title,
    required String date,
    required int fromHour,
    required int toHour,
    required int maxPlayers,
    String? playerName,
    String? playerPhone,
  }) async {
    final res = await http
        .post(
          _uri('/open-matches'),
          headers: {
            'Content-Type': 'application/json',
            ..._customerHeaders(customerSessionId),
          },
          body: jsonEncode({
            'courtId': courtId,
            'title': title,
            'date': date,
            'fromHour': fromHour,
            'toHour': toHour,
            'maxPlayers': maxPlayers,
            'playerName': playerName,
            'playerPhone': playerPhone,
          }),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception(_extractError(res.body, 'Could not create open match'));
    }
    clearOpenMatchesCache();
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> joinOpenMatch({
    required String openMatchId,
    required String customerSessionId,
    String? playerName,
    String? playerPhone,
  }) async {
    final res = await http
        .post(
          _uri('/open-matches/$openMatchId/join'),
          headers: {
            'Content-Type': 'application/json',
            ..._customerHeaders(customerSessionId),
          },
          body: jsonEncode({
            'playerName': playerName,
            'playerPhone': playerPhone,
          }),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception(_extractError(res.body, 'Could not join open match'));
    }
    clearOpenMatchesCache();
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> uploadOpenMatchPlayerScreenshot({
    required String openMatchId,
    required String playerId,
    required String customerSessionId,
    required String fileName,
    String? path,
    Uint8List? bytes,
  }) async {
    final uri = _uri('/open-matches/$openMatchId/players/$playerId/payment-screenshot');
    final request = http.MultipartRequest('POST', uri);
    request.headers.addAll(_customerHeaders(customerSessionId));
    final safeName = fileName.isNotEmpty ? fileName : 'player-receipt.png';
    if (bytes != null && bytes.isNotEmpty) {
      request.files.add(http.MultipartFile.fromBytes('screenshot', bytes, filename: safeName));
    } else if (path != null && path.isNotEmpty) {
      request.files.add(await http.MultipartFile.fromPath('screenshot', path, filename: safeName));
    } else {
      throw Exception('No image file selected.');
    }
    final streamed = await request.send();
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception(_extractError(res.body, 'Failed to upload receipt'));
    }
    clearOpenMatchesCache();
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<void> leaveOpenMatch({
    required String openMatchId,
    required String playerId,
    required String customerSessionId,
  }) async {
    final res = await http
        .delete(
          _uri('/open-matches/$openMatchId/players/$playerId'),
          headers: _customerHeaders(customerSessionId),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode != 204 && res.statusCode != 200) {
      throw Exception(_extractError(res.body, 'Could not leave open match'));
    }
    clearOpenMatchesCache();
  }

  static Future<Map<String, dynamic>> getPlayerProfile(String customerId) async {
    final res = await http
        .get(_uri('/players/$customerId/profile'), headers: _customerHeaders(''))
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Could not load player profile'));
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<List<dynamic>> getRefereeMatches(String refereeToken) async {
    final res = await http
        .get(
          _uri('/referee/matches'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $refereeToken',
          },
        )
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Could not load referee matches'));
    }
    return jsonDecode(res.body) as List<dynamic>;
  }

  static Future<List<dynamic>> getAvailableRefereeMatches(String refereeToken) async {
    final res = await http
        .get(
          _uri('/referee/available-matches'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $refereeToken',
          },
        )
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Could not load available matches'));
    }
    return jsonDecode(res.body) as List<dynamic>;
  }

  static Future<void> claimRefereeMatch(String matchId, String refereeToken) async {
    final res = await http
        .post(
          _uri('/referee/matches/$matchId/claim'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $refereeToken',
          },
        )
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Could not claim match'));
    }
  }

  static Future<void> finishRefereeMatch(String matchId, String refereeToken) async {
    final res = await http
        .post(
          _uri('/referee/matches/$matchId/finish'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $refereeToken',
          },
        )
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Could not finish match'));
    }
  }

  static Future<void> recordRefereeResult({
    required String matchId,
    required String refereeToken,
    required String winningTeam,
    required List<Map<String, dynamic>> players,
  }) async {
    final res = await http
        .post(
          _uri('/referee/matches/$matchId/result'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $refereeToken',
          },
          body: jsonEncode({
            'winningTeam': winningTeam,
            'players': players,
          }),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Could not save match result'));
    }
  }

  static Future<void> addRefereeVideo({
    required String matchId,
    required String refereeToken,
    required String youtubeUrl,
    required String title,
    int? startTimeSeconds,
  }) async {
    final res = await http
        .post(
          _uri('/referee/matches/$matchId/video'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $refereeToken',
          },
          body: jsonEncode({
            'youtubeUrl': youtubeUrl.trim(),
            'title': title.trim(),
            'startTimeSeconds': startTimeSeconds,
          }),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Could not save video link'));
    }
  }

  static Future<Map<String, dynamic>> verifyCustomerEmail({
    required String email,
    required String code,
  }) async {
    final res = await http
        .post(
          _uri('/auth/customer/verify-email'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email.trim(), 'code': code.trim()}),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Invalid verification code'));
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> resendCustomerVerification({
    required String email,
  }) async {
    final res = await http
        .post(
          _uri('/auth/customer/resend-verification'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email.trim()}),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Could not resend code'));
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> loginWithGoogle({
    required String customerSessionId,
    String? idToken,
    String? accessToken,
  }) async {
    final res = await http
        .post(
          _uri('/auth/customer/google'),
          headers: {
            'Content-Type': 'application/json',
            ..._customerHeaders(customerSessionId),
          },
          body: jsonEncode({
            if (idToken != null && idToken.isNotEmpty) 'idToken': idToken,
            if (accessToken != null && accessToken.isNotEmpty) 'accessToken': accessToken,
          }),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Google sign-in failed'));
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static String customerAvatarUrl(String customerId, {int? version}) {
    final base = _uri('/auth/customer/$customerId/avatar').toString();
    return version != null ? '$base?v=$version' : base;
  }

  static Future<Map<String, dynamic>> updateCustomerProfile({
    required String customerSessionId,
    required String name,
    required String phone,
    String? gender,
  }) async {
    final res = await http
        .put(
          _uri('/auth/customer/profile'),
          headers: {
            'Content-Type': 'application/json',
            ..._customerHeaders(customerSessionId),
          },
          body: jsonEncode({
            'name': name.trim(),
            'phone': phone.trim(),
            if (gender != null && gender.isNotEmpty) 'gender': gender,
          }),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Failed to update profile'));
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> uploadCustomerAvatar({
    required String customerSessionId,
    required List<int> bytes,
    required String filename,
  }) async {
    final req = http.MultipartRequest('POST', _uri('/auth/customer/avatar'));
    req.headers.addAll(_customerHeaders(customerSessionId));
    req.files.add(http.MultipartFile.fromBytes('avatar', bytes, filename: filename));
    final streamed = await req.send().timeout(_defaultTimeout);
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Failed to upload avatar'));
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> getNotifications({
    required String customerSessionId,
    int limit = 50,
  }) async {
    final res = await http
        .get(
          _uri('/notifications?limit=$limit'),
          headers: _customerHeaders(customerSessionId),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Failed to load notifications'));
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<void> markNotificationRead({
    required String customerSessionId,
    required String notificationId,
  }) async {
    final res = await http
        .post(
          _uri('/notifications/$notificationId/read'),
          headers: _customerHeaders(customerSessionId),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Failed to mark notification read'));
    }
  }

  static Future<void> markAllNotificationsRead({
    required String customerSessionId,
  }) async {
    final res = await http
        .post(
          _uri('/notifications/read-all'),
          headers: _customerHeaders(customerSessionId),
        )
        .timeout(_defaultTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractError(res.body, 'Failed to mark all notifications read'));
    }
  }

  static String _extractError(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is String && decoded.trim().isNotEmpty) return decoded;
      if (decoded is Map<String, dynamic>) {
        return decoded['message']?.toString() ?? decoded['error']?.toString() ?? fallback;
      }
    } catch (_) {}
    return fallback;
  }
}

class _CacheEntry<T> {
  final T data;
  final DateTime expiresAt;

  _CacheEntry(this.data, this.expiresAt);

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

