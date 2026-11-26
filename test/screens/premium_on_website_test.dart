// Google Play Billing isn't available to Ollie yet, so Premium is
// bought on the website. The paywall must sell nothing in-app (and
// never touch the billing plugin), and in the Play Store build must
// not link to a payment page -- Google Play's Payments policy. A web
// subscription must not send people to Google Play to manage it.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ollie_app/config/store_build.dart';
import 'package:ollie_app/screens/paywall_screen.dart';
import 'package:ollie_app/screens/settings_screen.dart';

void main() {
  test('Play Billing is switched off in every build', () {
    expect(playBillingEnabled, isFalse);
  });

  for (final size in const [Size(393, 851), Size(320, 568)]) {
    testWidgets('the paywall points to the website and sells nothing in-app (${size.width.toInt()}px)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // No billing plugin is mocked: any in-app purchase call would throw.
      await tester.pumpWidget(const MaterialApp(home: PaywallScreen()));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Premium is available on our website'), findsOneWidget);
      expect(find.text('restore purchases'), findsNothing);
      expect(find.textContaining(r'$9.99'), findsNothing);
      expect(find.byType(TextButton), findsNothing, reason: 'no link or button to a payment page');
      // The Play build may say where to upgrade but not give the address;
      // the directly shared APK isn't on Google Play.
      expect(find.textContaining('ourollie.space'), isPlayStoreBuild ? findsNothing : findsOneWidget);
    });
  }

  testWidgets('Settings: a web subscription is managed on the website, not Google Play', (tester) async {
    tester.view.physicalSize = const Size(393, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'access_token': 'token-1'});

    final client = MockClient((request) async {
      switch (request.url.path) {
        case '/settings/usage':
          return http.Response(jsonEncode({'is_premium': true, 'messages_used_today': 3, 'daily_limit': 20}), 200);
        case '/premium/status':
          return http.Response(
            jsonEncode({'is_premium': true, 'product_id': 'ollie_premium_yearly_web', 'expiry_time_millis': 1798761600000}),
            200,
          );
        default:
          return http.Response('{}', 200);
      }
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: SettingsScreen(phoneNumber: '')));
      await tester.pumpAndSettle();
      expect(find.text('Yearly'), findsOneWidget, reason: 'web plans get a real plan name');

      await tester.ensureVisible(find.text('Manage subscription'));
      await tester.tap(find.text('Manage subscription'));
      await tester.pumpAndSettle();
    }, () => client);

    expect(find.textContaining("isn't in Google Play"), findsOneWidget);
    expect(find.textContaining('Lemon Squeezy receipt email'), findsOneWidget);
  });
}
