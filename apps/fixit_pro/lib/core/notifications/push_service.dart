// The newest firebase_messaging marks getToken/onTokenRefresh as deprecated in
// favour of Firebase installation IDs (FIDs). They still work, and the backend
// sends to registration tokens. Moving to FIDs (the app and the backend
// together) is a planned change for the final hardening phase.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../firebase/firebase_bootstrap.dart';

/// Asks for permission and tells the backend which phone to push to.
abstract class PushService {
  Future<void> register();
}

/// Push messages are a bonus, so every failure here is swallowed: the app
/// works the same without them (the in-app bell still shows everything).
/// Firebase is only touched inside [register], never when this is created.
class FirebasePushService implements PushService {
  StreamSubscription<String>? _refreshSub;

  @override
  Future<void> register() async {
    if (kIsWeb) return; // Web push needs a VAPID key: not part of this app.
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      final token = await messaging.getToken();
      if (token == null) return;
      await _send(token);
      _refreshSub ??= messaging.onTokenRefresh.listen(_send, onError: (_) {});
    } catch (_) {
      // No Google services on this device, no permission, offline...
    }
  }

  Future<void> _send(String token) async {
    try {
      final FirebaseFunctions functions = FirebaseBootstrap.functions;
      await functions.httpsCallable('register_device_token').call({
        'token': token,
        'platform':
            defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      });
    } catch (_) {}
  }
}
