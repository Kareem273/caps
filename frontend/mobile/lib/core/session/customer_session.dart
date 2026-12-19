import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CustomerAuthProfile {
  final String id;
  final String name;
  final String email;
  final String phone;
  final String token;
  final String? gender;

  const CustomerAuthProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.token,
    this.gender,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'phone': phone,
        'token': token,
        if (gender != null) 'gender': gender,
      };

  static CustomerAuthProfile? fromJson(Map<String, dynamic>? map) {
    if (map == null) return null;
    final token = map['token']?.toString() ?? '';
    final email = map['email']?.toString() ?? '';
    if (token.isEmpty || email.isEmpty) return null;
    return CustomerAuthProfile(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      email: email,
      phone: map['phone']?.toString() ?? '',
      token: token,
      gender: map['gender']?.toString(),
    );
  }
}

class CustomerSession {
  static const _storageKey = 'customer_session_v1';
  static const _authKey = 'customer_auth_profile_v1';

  static final ValueNotifier<CustomerAuthProfile?> authNotifier =
      ValueNotifier<CustomerAuthProfile?>(null);

  static Future<String> getOrCreate() async {
    final preferences = await SharedPreferences.getInstance();
    final existing = preferences.getString(_storageKey);
    if (existing != null && existing.length >= 32) return existing;

    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final session = base64UrlEncode(bytes).replaceAll('=', '');
    await preferences.setString(_storageKey, session);
    return session;
  }

  static Future<CustomerAuthProfile?> loadSavedAuth() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_authKey);
    if (raw == null || raw.isEmpty) {
      authNotifier.value = null;
      return null;
    }
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final profile = CustomerAuthProfile.fromJson(decoded);
      authNotifier.value = profile;
      return profile;
    } catch (_) {
      await preferences.remove(_authKey);
      authNotifier.value = null;
      return null;
    }
  }

  static Future<void> saveAuth(CustomerAuthProfile profile) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_authKey, jsonEncode(profile.toJson()));
    authNotifier.value = profile;
  }

  static Future<void> clearAuth() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_authKey);
    authNotifier.value = null;
  }
}
