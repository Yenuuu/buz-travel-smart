import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_background_service_android/flutter_background_service_android.dart';
import 'package:geolocator/geolocator.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:shared_preferences/shared_preferences.dart';
import '../constants.dart';

@pragma('vm:entry-point')
class BackgroundTrackingService {
  static final BackgroundTrackingService _instance = BackgroundTrackingService._internal();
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
    String? tripSessionId;
    
    // Listen for start tracking command from UI
    service.on('startTracking').listen((event) async {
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
        service.invoke('statusUpdate', {'status': 'connected'});
      });

      socket!.onReconnect((_) {
        debugPrint("Background Socket Reconnected");
        socket!.emit('join-trip', {'tripSessionId': tripSessionId});
        service.invoke('statusUpdate', {'status': 'connected'});
      });

      socket!.onDisconnect((_) {
        debugPrint("Background Socket Disconnected");
        service.invoke('statusUpdate', {'status': 'disconnected'});
      });

      socket!.onConnectError((err) {
        debugPrint("Background Socket ConnectError: $err");
        service.invoke('statusUpdate', {'status': 'error', 'message': err.toString()});
      });

      // Heartbeat listener to ensure connection is alive
      Timer.periodic(const Duration(seconds: 30), (timer) {
        if (socket == null) {
          timer.cancel();
          return;
        }
        if (socket!.connected) {
          socket!.emit('heartbeat', {'tripSessionId': tripSessionId, 'timestamp': DateTime.now().toIso8601String()});
        }
      });

      // Start Location Updates
      const locationSettings = LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      );

      positionStream = Geolocator.getPositionStream(locationSettings: locationSettings).listen((position) {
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
        }
        
        // Notify UI of last location for dashboard preview
        service.invoke('locationUpdate', {
          'latitude': position.latitude,
          'longitude': position.longitude,
          'speed': speed,
        });
      });
    });

    // Handle stop tracking
    service.on('stopTracking').listen((event) {
      positionStream?.cancel();
      socket?.disconnect();
      socket?.dispose();
      
      if (service is AndroidServiceInstance) {
        service.setForegroundNotificationInfo(
          title: "BuZ Tracking",
          content: "Ready for your next journey.",
        );
      }
      
      service.invoke('statusUpdate', {'status': 'idle'});
    });
  }
}
