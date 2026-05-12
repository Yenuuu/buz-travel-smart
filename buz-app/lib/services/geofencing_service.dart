import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import 'backend_client.dart';
import 'notification_service.dart';

/// Handles background geofencing and onboard verification via periodic timers.
class GeofencingService {
  final NotificationService _notifications = NotificationService();
  Timer? _geofenceTimer;
  Timer? _onboardTimer;

  final _storage = const FlutterSecureStorage();

  // Keep track of notified buses to avoid spamming
  final Set<String> _notifiedBuses = {};

  Future<String?> _getUserId() async {
    final userDataStr = await _storage.read(key: 'user_data');
    if (userDataStr == null) return null;
    final user = jsonDecode(userDataStr);
    return user['id'];
  }

  Future<String?> _getToken() async {
    return await _storage.read(key: 'jwt_token');
  }

  Map<String, String> _authHeaders(String? token) => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<http.Response> _postWithFallback(
    String endpoint,
    Map<String, dynamic> body,
    Map<String, String> headers,
  ) async {
    return BackendClient.send(
      (baseUrl) => http.post(
        Uri.parse('$baseUrl$endpoint'),
        headers: headers,
        body: jsonEncode(body),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // startMonitoring
  // Polls every 15s: gets GPS position → POST /api/trips/geofence-check
  // Calls onBusNearby with the list of nearby buses if any found.
  // ──────────────────────────────────────────────────────────────────────────
  void startMonitoring({required Function(List<dynamic>) onBusNearby}) {
    _geofenceTimer?.cancel();
    _geofenceTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      try {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );
        final userId = await _getUserId();
        final token = await _getToken();

        if (userId == null) return;

        final response = await _postWithFallback(
          '/api/trips/geofence-check',
          {
            'userId': userId,
            'userLatitude': position.latitude,
            'userLongitude': position.longitude,
          },
          _authHeaders(token),
        );

        if (response.statusCode == 200) {
          final result = jsonDecode(response.body);
          final List<dynamic> nearbyBuses =
              result is List ? result : (result['nearbyBuses'] ?? []);

          if (nearbyBuses.isNotEmpty) {
            onBusNearby(nearbyBuses);

            // Trigger local notification for the first nearby bus detected
            final firstBus = nearbyBuses[0];
            final busId = firstBus['busId'].toString();
            final plateNumber =
                firstBus['plateNumber'] ?? firstBus['busPlate'] ?? 'Unknown';
            final distanceMetres = firstBus['distanceMetres'];
            final arrivalText = firstBus['estimatedArrival'] != null
                ? 'arriving in approx. ${firstBus['estimatedArrival']} min'
                : distanceMetres != null
                    ? 'about ${distanceMetres}m away'
                    : 'nearby';

            if (!_notifiedBuses.contains(busId)) {
              _notifications.showLocalNotification(
                title: "Bus Nearby! 🚌",
                body: "Bus $plateNumber is $arrivalText.",
              );
              _notifiedBuses.add(busId);
            }
          } else {
            // Clear cache if no buses nearby so we can notify again later
            _notifiedBuses.clear();
          }
        }
      } catch (e) {
        debugPrint('[GeofencingService] startMonitoring error: $e');
      }
    });
  }

  // ──────────────────────────────────────────────────────────────────────────
  // stopMonitoring
  // ──────────────────────────────────────────────────────────────────────────
  void stopMonitoring() {
    _geofenceTimer?.cancel();
    _geofenceTimer = null;
  }

  // ──────────────────────────────────────────────────────────────────────────
  // startOnboardVerification
  // Polls every 60s: gets GPS → POST /api/trips/verify-still-onboard
  // Calls onAlightDetected() if server returns onBoard: false
  // ──────────────────────────────────────────────────────────────────────────
  void startOnboardVerification({
    required String boardingSessionId,
    required VoidCallback onAlightDetected,
  }) {
    _onboardTimer?.cancel();
    _onboardTimer = Timer.periodic(const Duration(seconds: 60), (_) async {
      try {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );
        final token = await _getToken();

        final response = await _postWithFallback(
          '/api/trips/verify-still-onboard',
          {
            'boardingSessionId': boardingSessionId,
            'userLatitude': position.latitude,
            'userLongitude': position.longitude,
          },
          _authHeaders(token),
        );

        if (response.statusCode == 200) {
          final result = jsonDecode(response.body);
          if (result['onBoard'] == false) {
            onAlightDetected();
          }
        }
      } catch (e) {
        debugPrint('[GeofencingService] startOnboardVerification error: $e');
      }
    });
  }

  // ──────────────────────────────────────────────────────────────────────────
  // stopVerification
  // ──────────────────────────────────────────────────────────────────────────
  void stopVerification() {
    _onboardTimer?.cancel();
    _onboardTimer = null;
  }
}
