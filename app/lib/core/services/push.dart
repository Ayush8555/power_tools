import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';

/// Where a notification / banner / reminder link goes inside the app.
String? linkPath(String? type, String? value) {
  if (value == null || value.isEmpty) return type == 'booking' ? '/bookings' : null;
  return switch (type) {
    'booking' => '/booking/$value',
    'product' => '/product/$value',
    'subcategory' => '/category/_?sub=$value',
    'pending' => '/pending',
    _ => null,
  };
}

Future<void> openLink(BuildContext context, String? type, String? value, void Function(String) push) async {
  if (type == 'url' && value != null && value.startsWith('http')) {
    await launchUrl(Uri.parse(value), mode: LaunchMode.externalApplication);
    return;
  }
  final p = linkPath(type, value);
  if (p != null) push(p);
}

/// FCM + local notifications. Two Android channels (PRD 9): order updates (high) and offers (default).
abstract final class Push {
  static final _local = FlutterLocalNotificationsPlugin();
  static final opened = StreamController<String>.broadcast();
  static String? pendingOpen;
  static bool _ready = false;

  static const _orders = AndroidNotificationChannel('orders', 'Order updates', importance: Importance.high);
  static const _offers = AndroidNotificationChannel('offers', 'Offers and reminders', importance: Importance.defaultImportance);

  static Future<void> init() async {
    if (kIsWeb) return;
    final android = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(_orders);
    await android?.createNotificationChannel(_offers);
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_brand'),
        iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
      onDidReceiveNotificationResponse: (r) => _open(r.payload),
    );
    FirebaseMessaging.onMessage.listen(_showForeground);
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(_payload(m.data)));
    final first = await FirebaseMessaging.instance.getInitialMessage();
    if (first != null) pendingOpen = linkPathFromData(first.data);
    _ready = true;
  }

  static String _payload(Map<String, dynamic> d) => '${d['link_type'] ?? 'none'}|${d['link_value'] ?? ''}';
  static String? linkPathFromData(Map<String, dynamic> d) => linkPath(d['link_type'] as String?, d['link_value'] as String?) ??
      (d['type'] == 'order' ? '/bookings' : '/notifications');

  static void _open(String? payload) {
    if (payload == null) return;
    final parts = payload.split('|');
    final path = linkPath(parts.first, parts.length > 1 ? parts[1] : null) ?? '/notifications';
    opened.add(path);
  }

  static Future<void> _showForeground(RemoteMessage m) async {
    final n = m.notification;
    if (n == null) return;
    final orders = m.data['type'] == 'order' || m.data['type'] == 'stock' || m.data['type'] == 'account';
    final ch = orders ? _orders : _offers;
    await _local.show(
      id: m.hashCode,
      title: n.title,
      body: n.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(ch.id, ch.name,
            importance: ch.importance, priority: orders ? Priority.high : Priority.defaultPriority, color: const Color(0xFFC2410C)),
        iOS: const DarwinNotificationDetails(),
      ),
      payload: _payload(m.data),
    );
  }

  /// Asks the OS permission (Android 13+ / iOS). Returns true when allowed.
  static Future<bool> requestPermission() async {
    if (kIsWeb || !_ready) return false;
    final r = await FirebaseMessaging.instance.requestPermission();
    return r.authorizationStatus == AuthorizationStatus.authorized || r.authorizationStatus == AuthorizationStatus.provisional;
  }

  static Future<void> register(Api api) async {
    if (kIsWeb || !_ready) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      final info = await PackageInfo.fromPlatform();
      String? model;
      if (Platform.isAndroid) {
        final a = await DeviceInfoPlugin().androidInfo;
        model = '${a.manufacturer} ${a.model}';
      } else if (Platform.isIOS) {
        model = (await DeviceInfoPlugin().iosInfo).utsname.machine;
      }
      await api.registerDevice(token, Platform.isIOS ? 'ios' : 'android', info.version, model);
      FirebaseMessaging.instance.onTokenRefresh.listen((t) => api.registerDevice(t, Platform.isIOS ? 'ios' : 'android', info.version, model));
    } catch (_) {/* push is best effort */}
  }

  static Future<void> unregister(Api api) async {
    if (kIsWeb || !_ready) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await api.unregisterDevice(token);
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }
}
