// Purpose: Initializes local notification channels used by tracking and safety features.
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Ensure Firebase is initialized for background isolate
  await Firebase.initializeApp();
  debugPrint("Handling a background message: ${message.messageId}");
}

@pragma('vm:entry-point')
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  FirebaseMessaging? _fcm;

  Future<void> initialize() async {
    // 1. Initialize Local Notifications
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    // Explicitly create the tracking channel for the foreground service
    const AndroidNotificationChannel trackingChannel =
        AndroidNotificationChannel(
      'buz_tracking', // id
      'BuZ Tracking', // name
      description: 'Used for live journey tracking', // description
      importance: Importance
          .high, // Increased importance for foreground service reliability
    );

    // Create the channel on Android
    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(trackingChannel);

    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
    );

    await _localNotifications.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: (NotificationResponse details) {
        // Handle notification tap logic here
      },
    );

    // 2. Initialize Firebase Messaging
    if (Firebase.apps.isNotEmpty) {
      try {
        _fcm = FirebaseMessaging.instance;

        FirebaseMessaging.onBackgroundMessage(
            _firebaseMessagingBackgroundHandler);

        // Handle foreground messages
        FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          debugPrint(
              "Foreground message received: ${message.notification?.body}");
          if (message.notification != null) {
            showLocalNotification(
              title: message.notification!.title ?? "BuZ Alert",
              body: message.notification!.body ?? "",
            );
          }
        });
      } catch (e) {
        debugPrint("Error initializing Firebase Messaging: $e");
      }
    } else {
      debugPrint(
          "NotificationService: Firebase not initialized. Skipping FCM setup.");
    }
    if (_fcm != null) {
      FirebaseMessaging.onBackgroundMessage(
          _firebaseMessagingBackgroundHandler);

      // Handle foreground messages
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint(
            "Foreground message received: ${message.notification?.body}");
        if (message.notification != null) {
          showLocalNotification(
            title: message.notification!.title ?? "BuZ Alert",
            body: message.notification!.body ?? "",
          );
        }
      });
    }

    // Request permissions (especially for iOS)
    if (_fcm != null) {
      NotificationSettings settings = await _fcm!.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      debugPrint('User granted permission: ${settings.authorizationStatus}');
    }
  }

  Future<String?> getFCMToken() async {
    try {
      if (_fcm == null) return null;
      return await _fcm!.getToken();
    } catch (e) {
      debugPrint("Error getting FCM token: $e");
      return null;
    }
  }

  Future<void> showLocalNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    const AndroidNotificationDetails androidPlatformChannelSpecifics =
        AndroidNotificationDetails(
      'buz_alerts',
      'BuZ Notifications',
      channelDescription: 'Important alerts regarding your journeys',
      importance: Importance.max,
      priority: Priority.high,
      showWhen: true,
    );

    const NotificationDetails platformChannelSpecifics = NotificationDetails(
      android: androidPlatformChannelSpecifics,
    );

    await _localNotifications.show(
      id: DateTime.now().millisecond,
      title: title,
      body: body,
      notificationDetails: platformChannelSpecifics,
      payload: payload,
    );
  }
}
