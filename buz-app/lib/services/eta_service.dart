// Purpose: Calculates estimated travel times from coordinates and speed.
import 'dart:math';

class ETAService {
  /// Calculates the Haversine distance between two coordinates in kilometers.
  static double haversineKm(
      double lat1, double lng1, double lat2, double lng2) {
    double dLat = (lat2 - lat1) * pi / 180;
    double dLon = (lng2 - lng1) * pi / 180;

    double a = sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1 * pi / 180) *
            cos(lat2 * pi / 180) *
            sin(dLon / 2) *
            sin(dLon / 2);

    return 6371 * 2 * atan2(sqrt(a), sqrt(1 - a));
  }

  /// Calculates the ETA in minutes based on distance and speed.
  static int calculateETA(double busLat, double busLng, double stopLat,
      double stopLng, double speedKmh) {
    double dist = haversineKm(busLat, busLng, stopLat, stopLng);
    double speed = speedKmh <= 0 ? 30.0 : speedKmh; // Fallback to 30 km/h
    return (dist / speed * 60).round();
  }
}
