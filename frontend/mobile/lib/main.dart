import 'package:flutter/material.dart';

import 'package:yalla_match/app/yalla_match_app.dart';
import 'package:yalla_match/core/network/api_service.dart';
import 'package:yalla_match/core/session/customer_session.dart';

export 'package:yalla_match/app/yalla_match_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final saved = await CustomerSession.loadSavedAuth();
  final guestSession = await CustomerSession.getOrCreate();
  ApiService.setCustomerToken(saved?.token);
  runApp(YallahMatchApp(
    initialAuth: saved,
    initialSession: guestSession,
  ));
}
