import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  factory NotificationService() => _instance;

  NotificationService._();

  static final NotificationService _instance = NotificationService._();

  static const String _appType = 'user';
  static const String _customChannelId = 'user_all_custom_v1';
  static const String _customChannelName = 'User Order Alerts';
  static const String _customChannelDescription = 'All user notifications with custom alert sound';

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();

  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<User?>? _authSub;
  bool _initialised = false;

  Future<void> initialise() async {
    if (_initialised) return;

    final messagingEnabled = await _requestPermissionSafely();
    await _initLocalNotificationsSafely();
    await _createAndroidChannelsSafely();

    if (messagingEnabled) {
      await _syncCurrentTokenSafely();
      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
      _tokenRefreshSub = _messaging.onTokenRefresh.listen((token) {
        unawaited(_upsertToken(token));
      });
      _authSub = _auth.authStateChanges().listen((_) {
        unawaited(_syncCurrentTokenSafely());
      });
    }

    _initialised = true;
  }

  Future<bool> _requestPermissionSafely() async {
    try {
      await _messaging.requestPermission(alert: true, badge: true, sound: true);
      return true;
    } on FirebaseException catch (error) {
      // Browser users can block notifications permanently; startup must continue.
      if (error.code == 'permission-blocked' || error.code == 'permission-denied') {
        debugPrint('FCM permission not granted: ${error.code}');
        return false;
      }
      debugPrint('FCM permission request failed: ${error.code}');
      return false;
    } catch (error) {
      debugPrint('FCM permission request failed: $error');
      return false;
    }
  }

  Future<void> _initLocalNotificationsSafely() async {
    try {
      await _initLocalNotifications();
    } catch (error) {
      debugPrint('Local notification init skipped: $error');
    }
  }

  Future<void> _createAndroidChannelsSafely() async {
    try {
      await _createAndroidChannels();
    } catch (error) {
      debugPrint('Android notification channel setup skipped: $error');
    }
  }

  Future<void> _syncCurrentTokenSafely() async {
    try {
      await _syncCurrentToken();
    } on FirebaseException catch (error) {
      if (error.code == 'permission-blocked' || error.code == 'permission-denied') {
        debugPrint('FCM token fetch skipped: ${error.code}');
        return;
      }
      debugPrint('FCM token sync failed: ${error.code}');
    } catch (error) {
      debugPrint('FCM token sync failed: $error');
    }
  }

  Future<void> dispose() async {
    await _tokenRefreshSub?.cancel();
    await _authSub?.cancel();
  }

  Future<void> simulateIncomingNotification(String title, String body) async {
    await _showLocalNotification(
      title: title,
      body: body,
      type: 'simulation',
      payload: const <String, String>{'type': 'simulation'},
    );
  }

  Future<void> _initLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);
    await _localNotifications.initialize(initSettings);
  }

  Future<void> _createAndroidChannels() async {
    if (!defaultTargetPlatform.name.toLowerCase().contains('android')) {
      return;
    }

    const customChannel = AndroidNotificationChannel(
      _customChannelId,
      _customChannelName,
      description: _customChannelDescription,
      importance: Importance.max,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('user'),
    );

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(customChannel);
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    final data = message.data.map((key, value) => MapEntry(key, value.toString()));
    final title = message.notification?.title ?? data['title'] ?? 'Zudex Update';
    final body = message.notification?.body ?? data['body'] ?? 'You have a new update.';
    final type = data['type'] ?? 'general';

    await _showLocalNotification(
      title: title,
      body: body,
      type: type,
      payload: data,
    );
  }

  Future<void> _showLocalNotification({
    required String title,
    required String body,
    required String type,
    required Map<String, String> payload,
  }) async {
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _customChannelId,
        _customChannelName,
        channelDescription: _customChannelDescription,
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        sound: const RawResourceAndroidNotificationSound('user'),
        icon: '@mipmap/ic_launcher',
        color: const Color(0xFF22C55E),
        styleInformation: BigTextStyleInformation(body),
      ),
    );

    final id = DateTime.now().millisecondsSinceEpoch.remainder(1000000);
    await _localNotifications.show(id, title, body, details, payload: jsonEncode(payload));
    debugPrint('FCM foreground notification shown: $type');
  }

  Future<void> _syncCurrentToken() async {
    final token = await _messaging.getToken();
    if (token == null || token.trim().isEmpty) return;
    await _upsertToken(token);
  }

  Future<void> _upsertToken(String token) async {
    final user = _auth.currentUser;
    if (user == null) return;

    final uid = user.uid;
    final tokenId = base64UrlEncode(utf8.encode('$_appType:$uid:$token')).replaceAll('=', '');
    final docRef = _firestore.collection('notification_tokens').doc(tokenId);

    await docRef.set({
      'uid': uid,
      'appType': _appType,
      'token': token,
      'platform': defaultTargetPlatform.name.toLowerCase(),
      'isActive': true,
      'updatedAt': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
