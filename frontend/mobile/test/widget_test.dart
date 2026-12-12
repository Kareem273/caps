import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_match/app/yalla_match_app.dart';
import 'package:yalla_match/core/localization/app_language.dart';
import 'package:yalla_match/features/auth/presentation/customer_auth_page.dart';
import 'package:yalla_match/features/auth/presentation/player_account_page.dart';
import 'package:yalla_match/features/bookings/presentation/booking_confirmed_page.dart';
import 'package:yalla_match/features/courts/presentation/home_page.dart';
import 'package:yalla_match/features/settings/presentation/settings_page.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLanguageManager.setLanguage('English');
  });

  testWidgets('LandingPage renders YALLA MATCH logo and entry cards', (WidgetTester tester) async {
    await tester.pumpWidget(const YallahMatchApp());
    await tester.pump();

    expect(find.text('YALLA MATCH'), findsOneWidget);
    expect(find.text('Player Sign In'), findsOneWidget);
    expect(find.text('Create Player Account'), findsOneWidget);
    expect(find.text('Guest Booking'), findsOneWidget);

    await tester.tap(find.text('العربية · EN'));
    await tester.pump();

    expect(find.text('تسجيل دخول اللاعب'), findsOneWidget);
  });

  testWidgets('CustomerAuthPage switches between Sign In and Create Account', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: CustomerAuthPage(initialIsSignUp: false)),
    );
    await tester.pump();

    expect(find.text('Player Account'), findsOneWidget);
    expect(find.text('Mobile phone'), findsNothing);

    await tester.tap(find.text('Create Account').first);
    await tester.pump();

    expect(find.text('Name'), findsOneWidget);
    expect(find.text('Mobile phone'), findsOneWidget);
  });

  testWidgets('HomePage renders Choose Your Game and nav tabs without Track card', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: HomePage(userId: 'test-session-1234567890123456789012')),
    );
    await tester.pump();

    expect(find.text('Choose Your Game'), findsOneWidget);
    expect(find.text('Football'), findsOneWidget);
    expect(find.text('Handball'), findsOneWidget);
    expect(find.text('Volleyball'), findsOneWidget);
    expect(find.text('Padel'), findsOneWidget);
    expect(find.text('Multipurpose'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Open Play'), findsOneWidget);
    expect(find.text('Cups'), findsOneWidget);
    expect(find.text('Track'), findsOneWidget);
    expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Track your booking'), findsNothing);
    expect(find.text('Player Account'), findsNothing);
    expect(find.byIcon(Icons.wb_sunny_outlined), findsNothing);
  });

  testWidgets('PlayerAccountPage renders account and My Bookings sections', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: PlayerAccountPage()));
    await tester.pump();

    expect(find.text('Player Account'), findsOneWidget);
    expect(find.text('My Bookings'), findsOneWidget);
  });

  testWidgets('BookingConfirmedPage and PolicyPage render core elements', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: BookingConfirmedPage(
          reservation: {
            'id': 'res-1',
            'courtName': 'ملعب مدرسة السويدي لكرة القدم',
            'date': '2026-12-11',
            'fromHour': 18,
            'toHour': 19,
            'customerName': 'Karim Adel',
            'trackingCode': 'YM-2044-X7K',
            'qrToken': 'YM-QR-123',
            'status': 'AwaitingPaymentScreenshot',
          },
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Booking submitted'), findsOneWidget);
    expect(find.text('YM-2044-X7K'), findsOneWidget);
    expect(find.text('Return home'), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: PolicyPage(initialTab: 0)));
    await tester.pump();

    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Information we collect'), findsOneWidget);

    await tester.tap(find.text('Terms'));
    await tester.pump();

    expect(find.text('Terms & Conditions'), findsOneWidget);
    expect(find.text('Booking confirmation'), findsOneWidget);
  });
}
