import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/core/notifications/notification_service.dart';
import 'package:yalla_match/core/session/customer_session.dart';
import 'package:yalla_match/features/courts/presentation/home_page.dart';
import 'package:yalla_match/features/landing/presentation/landing_page.dart';

class YallahMatchApp extends StatefulWidget {
  final CustomerAuthProfile? initialAuth;
  final String initialSession;

  const YallahMatchApp({
    super.key,
    this.initialAuth,
    this.initialSession = '',
  });

  @override
  State<YallahMatchApp> createState() => _YallahMatchAppState();
}

class _YallahMatchAppState extends State<YallahMatchApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestStartupPermissions();
    });
  }

  Future<void> _requestStartupPermissions() async {
    if (kIsWeb) return;
    try {
      await [
        Permission.notification,
        Permission.photos,
        Permission.storage,
      ].request();
    } catch (_) {}
    NotificationService.startPolling();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: AppLanguageManager.localeNotifier,
      builder: (context, currentLocale, child) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: currentLocale,
          supportedLocales: const [
            Locale('ar'),
            Locale('en'),
          ],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: ThemeData.dark().copyWith(
            scaffoldBackgroundColor: Colors.black,
            pageTransitionsTheme: const PageTransitionsTheme(
              builders: {
                TargetPlatform.android: CupertinoPageTransitionsBuilder(),
                TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
              },
            ),
          ),
          home: (widget.initialAuth != null && widget.initialAuth!.token.isNotEmpty)
              ? HomePage(userId: widget.initialSession)
              : const LandingPage(),
        );
      },
    );
  }
}
