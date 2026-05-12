import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../constants.dart';

@pragma('vm:entry-point')
class BackgroundTrackingService {
  static final BackgroundTrackingService _instance =
      BackgroundTrackingService._internal();
  factory BackgroundTrackingService() => _instance;
  BackgroundTrackingService._internal();

  static Future<void> initializeService() async {
    final service = FlutterBackgroundService();

    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onStart,
        autoStart: false,
        isForegroundMode: true,
        notificationChannelId: 'buz_tracking',
        initialNotificationTitle: 'BuZ Tracking',
        initialNotificationContent: 'Ready to track your journey.',
        foregroundServiceTypes: [AndroidForegroundType.location],
      ),
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: onStart,
        onBackground: onIosBackground,
      ),
    );
  }

  @pragma('vm:entry-point')
  static Future<bool> onIosBackground(ServiceInstance service) async {
    return true;
  }

  @pragma('vm:entry-point')
  static void onStart(ServiceInstance service) async {
    DartPluginRegistrant.ensureInitialized();

    if (service is AndroidServiceInstance) {
      // Immediate call to ensure the service is recognized as a foreground service
      // with the notification we configured in initializeService
      service.setAsForegroundService();

      service.on('setAsForeground').listen((event) {
        service.setAsForegroundService();
      });

      service.on('setAsBackground').listen((event) {
        service.setAsBackgroundService();
      });
    }

    service.on('stopService').listen((event) {
      service.stopSelf();
    });

    // ── Tracking Logic ───────────────────────────────────────────────────────
    IO.Socket? socket;
    StreamSubscription<Position>? positionStream;
    Timer? heartbeatTimer;
    String? tripSessionId;

    Future<void> postLocationFallback(Position position, double speed) async {
      final activeTripId = tripSessionId;
      if (activeTripId == null) return;

      Object? lastError;
      try {
        for (final baseUrl in apiBaseUrls) {
          try {
            await http
                .post(
                  Uri.parse('$baseUrl/api/trips/location'),
                  headers: const {'Content-Type': 'application/json'},
                  body: jsonEncode({
                    'tripSessionId': activeTripId,
                    'latitude': position.latitude,
                    'longitude': position.longitude,
                    'speed': speed,
                    'timestamp': DateTime.now().toIso8601String(),
                  }),
                )
                .timeout(const Duration(seconds: 5));
            return;
          } catch (error) {
            lastError = error;
          }
        }
      } catch (e) {
        lastError = e;
      }
      debugPrint('Location fallback failed: $lastError');
    }

    Future<void> stopCurrentTracking({bool notifyIdle = true}) async {
      heartbeatTimer?.cancel();
      heartbeatTimer = null;

      await positionStream?.cancel();
      positionStream = null;

      socket?.disconnect();
      socket?.dispose();
      socket = null;
      tripSessionId = null;

      if (service is AndroidServiceInstance) {
        service.setForegroundNotificationInfo(
          title: "BuZ Tracking",
          content: "Ready for your next journey.",
        );
      }

      if (notifyIdle) {
        service.invoke('statusUpdate', {'status': 'idle'});
      }
    }

    // Listen for start tracking command from UI
    service.on('startTracking').listen((event) async {
      await stopCurrentTracking(notifyIdle: false);

      tripSessionId = event?['tripSessionId'];
      final busPlate = event?['busPlate'] ?? 'Bus';

      if (tripSessionId == null) return;

      if (service is AndroidServiceInstance) {
        service.setForegroundNotificationInfo(
          title: "Tracking Active • $busPlate",
          content: "Helping passengers find your location.",
        );
      }

      // Initialize Socket with robust reconnection settings
      socket = IO.io(BASE_URL, <String, dynamic>{
        'transports': ['websocket'],
        'autoConnect': false,
        'reconnection': true,
        'reconnectionAttempts': double.infinity,
        'reconnectionDelay': 1000,
        'reconnectionDelayMax': 5000,
      });

      socket!.connect();

      socket!.onConnect((_) {
        debugPrint("Background Socket Connected");
        socket!.emit('join-trip', {'tripSessionId': tripSessionId});
        service.invoke('statusUpdate', {'status': 'tracking'});
      });

      socket!.onReconnect((_) {
        debugPrint("Background Socket Reconnected");
        socket!.emit('join-trip', {'tripSessionId': tripSessionId});
        service.invoke('statusUpdate', {'status': 'tracking'});
      });

      socket!.onDisconnect((_) {
        debugPrint("Background Socket Disconnected");
        service.invoke('statusUpdate', {'status': 'disconnected'});
      });

      socket!.onConnectError((err) {
        debugPrint("Background Socket ConnectError: $err");
        service.invoke(
            'statusUpdate', {'status': 'error', 'message': err.toString()});
      });

      // Heartbeat listener to ensure connection is alive
      heartbeatTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
        if (socket == null) {
          timer.cancel();
          return;
        }
        if (socket!.connected) {
          socket!.emit('heartbeat', {
            'tripSessionId': tripSessionId,
            'timestamp': DateTime.now().toIso8601String()
          });
        }
      });

      // Start Location Updates
      const locationSettings = LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      );

      positionStream =
          Geolocator.getPositionStream(locationSettings: locationSettings)
              .listen((position) {
        final speedKmh = position.speed * 3.6;
        final speed = speedKmh < 0 ? 0.0 : speedKmh;

        if (socket != null && socket!.connected) {
          socket!.emit('location', {
            'type': 'location',
            'tripSessionId': tripSessionId,
            'latitude': position.latitude,
            'longitude': position.longitude,
            'speed': speed,
            'timestamp': DateTime.now().toIso8601String(),
          });
        } else {
          unawaited(postLocationFallback(position, speed));
        }

        // Notify UI of last location for dashboard preview
        service.invoke('locationUpdate', {
          'latitude': position.latitude,
          'longitude': position.longitude,
          'speed': speed,
        });
      }, onError: (error) {
        debugPrint('Location stream error: $error');
        service.invoke(
          'statusUpdate',
          {'status': 'location_error', 'message': error.toString()},
        );
      });
    });

    // Handle stop tracking
    service.on('stopTracking').listen((event) async {
      await stopCurrentTracking();
    });
  }
}
