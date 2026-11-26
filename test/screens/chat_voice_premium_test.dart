// Voice is Premium-only (free users get text and ads). In the APK the
// real chat screen must show the "premium" sheet straight away for a
// known free user -- no recording, no request the server would refuse
// -- and must still let Premium users, or anyone whose status hasn't
// loaded yet, through to the server. The Play Store build shows voice
// as "coming soon" for everyone (see voice_record_button_test.dart).

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ollie_app/config/store_build.dart';
import 'package:ollie_app/screens/chat_screen.dart';
import 'package:ollie_app/widgets/voice_record_button.dart';

const _premiumSheet = 'talking with ollie is a premium thing';

const _history = [
  {'id': 'u-1', 'sender': 'user', 'message': 'hey', 'created_at': '2026-11-26T08:00:00Z'},
  {'id': 'o-1', 'sender': 'ollie', 'message': 'hey you! how was your day?', 'created_at': '2026-11-26T08:00:05Z'},
];

void _silencePlugins() {
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const plugins = [
    'plugins.flutter.io/google_mobile_ads',
    'plugins.flutter.io/path_provider',
    'xyz.luan/audioplayers',
    'com.dooboolab.flutter_sound',
    'flutter.baseflow.com/permissions',
  ];
  messenger.allMessagesHandler = (channel, handler, message) {
    if (plugins.any(channel.startsWith)) {
      return Future.value(const StandardMethodCodec().encodeSuccessEnvelope(null));
    }
    return handler != null ? handler(message) : messenger.delegate.send(channel, message);
  };
  addTearDown(() => messenger.allMessagesHandler = null);
}

Future<void> _step(WidgetTester tester, [int times = 10]) async {
  for (var i = 0; i < times; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the chat with /settings/usage answering [usage] (or a 500
/// when null) and runs [act] against the same fake server. Returns
/// every path the app requested during [act].
Future<List<String>> _withChat(
  WidgetTester tester, {
  required Map<String, dynamic>? usage,
  required Future<void> Function() act,
}) async {
  tester.view.physicalSize = const Size(393, 851);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  FlutterSecureStorage.setMockInitialValues({'access_token': 'token-1'});
  _silencePlugins();

  final requested = <String>[];
  var recording = false;
  final client = MockClient((request) async {
    if (recording) requested.add(request.url.path);
    switch (request.url.path) {
      case '/history':
        return http.Response(jsonEncode({'messages': _history}), 200);
      case '/settings/usage':
        return usage == null ? http.Response('{"detail": "down"}', 500) : http.Response(jsonEncode(usage), 200);
      case '/speak':
        return http.Response.bytes([1, 2, 3], 200, headers: {'content-type': 'audio/mpeg'});
      default:
        return http.Response('{}', 200);
    }
  });

  await http.runWithClient(() async {
    await tester.pumpWidget(const MaterialApp(home: ChatScreen(phoneNumber: '')));
    await _step(tester);
    recording = true;
    await act();
  }, () => client);
  return requested;
}

const _free = {'is_premium': false, 'voice_trial_seconds_remaining': 0, 'current_streak': 1};
const _premium = {'is_premium': true, 'current_streak': 1};

void main() {
  testWidgets('a free user tapping the speaker sees the premium sheet; nothing is sent', (tester) async {
    final requested = await _withChat(tester, usage: _free, act: () async {
      await tester.tap(find.byIcon(Icons.volume_up_rounded));
      await _step(tester);
    });
    expect(find.text(_premiumSheet), findsOneWidget);
    expect(requested, isNot(contains('/speak')));
  }, skip: voiceComingSoon);

  testWidgets('a free user holding the mic sees the premium sheet and nothing records', (tester) async {
    final requested = await _withChat(tester, usage: _free, act: () async {
      final gesture = await tester.startGesture(tester.getCenter(find.byType(VoiceRecordButton)));
      await tester.pump(const Duration(milliseconds: 600)); // past the long-press delay
      await gesture.up();
      await _step(tester);
    });
    expect(find.text(_premiumSheet), findsOneWidget);
    expect(tester.widget<VoiceRecordButton>(find.byType(VoiceRecordButton)).isListening, isFalse);
    expect(requested, isNot(contains('/chat/voice')));
  }, skip: voiceComingSoon);

  testWidgets('a Premium user tapping the speaker goes straight to the server', (tester) async {
    final requested = await _withChat(tester, usage: _premium, act: () async {
      await tester.tap(find.byIcon(Icons.volume_up_rounded));
      await _step(tester);
    });
    expect(requested, contains('/speak'));
    expect(find.text(_premiumSheet), findsNothing);
  }, skip: voiceComingSoon);

  testWidgets('if Premium status never loaded, voice is left to the server to decide', (tester) async {
    final requested = await _withChat(tester, usage: null, act: () async {
      await tester.tap(find.byIcon(Icons.volume_up_rounded));
      await _step(tester);
    });
    expect(requested, contains('/speak'));
  }, skip: voiceComingSoon);
}
