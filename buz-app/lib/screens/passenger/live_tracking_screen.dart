// Purpose: Builds the Live Tracking screen for the passenger area of the Flutter app.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:google_fonts/google_fonts.dart';

import '../../constants.dart';
import '../../services/backend_client.dart';
import '../../services/eta_service.dart';

class LiveTrackingScreen extends StatefulWidget {
  const LiveTrackingScreen({super.key});

  @override
  State<LiveTrackingScreen> createState() => _LiveTrackingScreenState();
}

class _LiveTrackingScreenState extends State<LiveTrackingScreen> {
  // Arguments
  String? tripSessionId;
  String? busPlate;
  String? routeId;
  String? routeName;
  Map<String, dynamic>? fromStop;
  Map<String, dynamic>? toStop;
  double? fare;
  bool _isBoardingConfirmed = false;

  // Map and Tracking Data
  GoogleMapController? _mapController;
  IO.Socket? _socket;
  int _etaMins = 0;
  int _journeyMins = 0;
  LatLng? _busLocation;
  LatLng? _userLocation;
  StreamSubscription<Position>? _userLocationStream;
  List<LatLng> _polylineCoordinates = [];
  final Set<Polyline> _polylines = {};
  final Set<Marker> _markers = {};
  final List<Map<String, dynamic>> _allStops = [];
  final Map<String, Map<String, dynamic>> _activeBuses = {};
  final Set<String> _joinedTripRooms = {};
  String? _selectedActiveTripId;
  bool _showFallbackMap = false;
  bool _hasInitialized = false;
  bool _isLoadingActiveBuses = false;
  String? _activeBusesError;
  Timer? _activeBusesRefreshTimer;

  // BitmapDescriptor for custom marker
  BitmapDescriptor? _busIcon;
  BitmapDescriptor? _selectedBusIcon;
  BitmapDescriptor? _stopIcon;
  BitmapDescriptor? _terminalStopIcon;
  BitmapDescriptor? _userIcon;

  bool get _isDiscoveryMode => tripSessionId == null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasInitialized) return;
    _hasInitialized = true;

    final args =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    if (args != null) {
      tripSessionId = args['tripSessionId'];
      busPlate = args['busPlate'];
      routeId = args['routeId']?.toString();
      routeName = args['routeName'];
      fromStop = args['fromStop'];
      toStop = args['toStop'];
      fare = args['fare']?.toDouble();
      _isBoardingConfirmed = args['isBoardingConfirmed'] ?? false;
    }

    _initScreen();
  }

  Future<void> _initScreen() async {
    await _loadMapIcons();

    if (_isDiscoveryMode) {
      await Future.wait([
        _fetchAllStops(),
        _fetchActiveBuses(),
      ]);
      unawaited(_startUserLocationTracking());
      _activeBusesRefreshTimer?.cancel();
      _activeBusesRefreshTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => unawaited(_fetchActiveBuses(showLoading: false)),
      );
    } else {
      await _fetchAllStops();
      _setStopMarkers();
      await _fetchInitialBusLocation();
      _drawPolyline();
      unawaited(_startUserLocationTracking());
    }

    _connectSocket();
    unawaited(_checkGoogleMapReachability());
  }

  Future<void> _checkGoogleMapReachability() async {
    try {
      final response = await http
          .get(Uri.parse('https://clients3.google.com/generate_204'))
          .timeout(const Duration(seconds: 5));
      if (!mounted) return;
      if (response.statusCode >= 400) {
        setState(() => _showFallbackMap = true);
      }
    } catch (e) {
      debugPrint('Google map tiles unavailable, using fallback map: $e');
      if (mounted) setState(() => _showFallbackMap = true);
    }
  }

  Future<void> _loadMapIcons() async {
    _busIcon = await _buildBusMarkerIcon(primaryBlue);
    _selectedBusIcon = await _buildBusMarkerIcon(busOrange);
    _stopIcon = await _buildStopMarkerIcon(primaryBlue);
    _terminalStopIcon = await _buildStopMarkerIcon(busOrange);
    _userIcon = await _buildUserMarkerIcon();
  }

  Future<BitmapDescriptor> _buildBusMarkerIcon(Color color) async {
    const markerScale = 1.5;
    const width = 116.0;
    const height = 86.0;
    final outputWidth = (width * markerScale).round();
    final outputHeight = (height * markerScale).round();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(markerScale);

    final shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(width / 2, height - 12),
        width: 68,
        height: 15,
      ),
      shadowPaint,
    );

    final sidePath = Path()
      ..moveTo(24, 28)
      ..lineTo(88, 28)
      ..lineTo(102, 44)
      ..lineTo(94, 62)
      ..lineTo(30, 62)
      ..lineTo(16, 45)
      ..close();
    canvas.drawPath(sidePath, Paint()..color = color);

    final topPath = Path()
      ..moveTo(29, 18)
      ..lineTo(79, 18)
      ..lineTo(88, 28)
      ..lineTo(24, 28)
      ..close();
    canvas.drawPath(
        topPath, Paint()..color = Color.lerp(color, Colors.white, 0.28)!);

    final frontPath = Path()
      ..moveTo(88, 28)
      ..lineTo(102, 44)
      ..lineTo(94, 62)
      ..lineTo(82, 50)
      ..close();
    canvas.drawPath(
        frontPath, Paint()..color = Color.lerp(color, Colors.black, 0.18)!);

    final windowPaint = Paint()..color = const Color(0xFFEAF6FF);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(30, 32, 20, 14), const Radius.circular(4)),
      windowPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(55, 32, 20, 14), const Radius.circular(4)),
      windowPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(81, 35, 11, 13), const Radius.circular(3)),
      Paint()..color = const Color(0xFFDDF2FF),
    );

    final stripePaint = Paint()
      ..color = Colors.white.withOpacity(0.82)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(30, 52), const Offset(75, 52), stripePaint);

    final wheelPaint = Paint()..color = const Color(0xFF1B2130);
    final hubPaint = Paint()..color = Colors.white;
    for (final wheel in const [Offset(36, 62), Offset(80, 62)]) {
      canvas.drawCircle(wheel, 9, wheelPaint);
      canvas.drawCircle(wheel, 4, hubPaint);
    }

    final image = await recorder.endRecording().toImage(
          outputWidth,
          outputHeight,
        );
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.fromBytes(byteData!.buffer.asUint8List());
  }

  Future<BitmapDescriptor> _buildStopMarkerIcon(Color color) async {
    const size = 58.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawCircle(const Offset(size / 2, size / 2 + 3), 17, shadowPaint);

    canvas.drawCircle(
      const Offset(size / 2, size / 2),
      18,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      const Offset(size / 2, size / 2),
      13,
      Paint()..color = color,
    );
    canvas.drawCircle(
      const Offset(size / 2, size / 2),
      5,
      Paint()..color = Colors.white,
    );

    final image = await recorder.endRecording().toImage(
          size.round(),
          size.round(),
        );
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.fromBytes(byteData!.buffer.asUint8List());
  }

  Future<BitmapDescriptor> _buildUserMarkerIcon() async {
    const size = 92.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(size / 2, 73),
        width: 62,
        height: 18,
      ),
      shadowPaint,
    );

    final markerPaint = Paint()..color = Colors.black;
    canvas.drawCircle(
      const Offset(size / 2, 72),
      18,
      markerPaint,
    );

    canvas.drawCircle(const Offset(size / 2, 23), 12, markerPaint);

    final bodyPath = Path()
      ..moveTo(31, 52)
      ..cubicTo(31, 38, 37, 34, 42, 34)
      ..quadraticBezierTo(46, 34, 50, 43)
      ..quadraticBezierTo(54, 34, 59, 34)
      ..cubicTo(65, 34, 70, 39, 70, 52)
      ..lineTo(69, 61)
      ..cubicTo(69, 66, 66, 68, 62, 68)
      ..lineTo(58, 68)
      ..lineTo(58, 78)
      ..cubicTo(58, 83, 55, 86, 50, 86)
      ..cubicTo(45, 86, 42, 83, 42, 78)
      ..lineTo(42, 68)
      ..lineTo(38, 68)
      ..cubicTo(34, 68, 31, 66, 31, 61)
      ..close();
    canvas.drawPath(bodyPath, markerPaint);

    final legCutPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      const Offset(size / 2, 66),
      const Offset(size / 2, 84),
      legCutPaint,
    );

    final image = await recorder.endRecording().toImage(
          size.round(),
          size.round(),
        );
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.fromBytes(byteData!.buffer.asUint8List());
  }

  void _setStopMarkers() {
    final routeStops = _routeStopsForCurrentJourney();
    final stopsToRender = routeStops.isNotEmpty
        ? routeStops
        : [
            if (fromStop != null) fromStop!,
            if (toStop != null) toStop!,
          ];

    if (stopsToRender.isEmpty) return;

    setState(() {
      _markers.removeWhere((m) =>
          m.markerId.value.startsWith('journey-stop-') ||
          m.markerId == const MarkerId('fromStop') ||
          m.markerId == const MarkerId('toStop'));

      for (var index = 0; index < stopsToRender.length; index += 1) {
        final stop = stopsToRender[index];
        final location = _latLngFromStop(stop);
        if (location == null) continue;
        final isTerminal = index == 0 || index == stopsToRender.length - 1;
        final stopId = stop['id']?.toString() ??
            '${location.latitude}-${location.longitude}';
        _markers.add(Marker(
          markerId: MarkerId('journey-stop-$stopId'),
          position: location,
          infoWindow: InfoWindow(title: stop['name']?.toString() ?? 'Bus stop'),
          icon: (isTerminal ? _terminalStopIcon : _stopIcon) ??
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          zIndex: isTerminal ? 2 : 1,
        ));
      }
    });
  }

  Future<List<dynamic>> _fetchActiveTrips() async {
    final response = await BackendClient.send(
      (baseUrl) => http.get(Uri.parse('$baseUrl/api/trips/active')),
    );
    if (response.statusCode != 200) return [];

    final data = jsonDecode(response.body);
    if (data is List) return data;
    if (data is Map && data['data'] is List) return data['data'] as List;
    return [];
  }

  Future<void> _fetchAllStops() async {
    try {
      final response = await BackendClient.send(
        (baseUrl) => http.get(Uri.parse('$baseUrl/api/search/stops')),
      );
      if (response.statusCode != 200) return;

      final data = jsonDecode(response.body);
      final stops = data is List ? data : (data['data'] ?? []);
      if (stops is! List || !mounted) return;

      setState(() {
        _allStops
          ..clear()
          ..addAll(stops
              .whereType<Map>()
              .map((stop) => Map<String, dynamic>.from(stop)));
        _syncSelectedRouteOverlay();
      });
    } catch (e) {
      debugPrint('Error fetching stops for map: $e');
    }
  }

  Future<void> _fetchInitialBusLocation() async {
    try {
      final trips = await _fetchActiveTrips();
      final myTrip = trips.firstWhere(
          (t) =>
              t['id'] == tripSessionId || t['tripSessionId'] == tripSessionId,
          orElse: () => null);

      if (myTrip is Map) {
        final lat = _readDouble(myTrip, [
          'currentLatitude',
          'currentLat',
          'lastLat',
          'latitude',
          'lat',
        ]);
        final lng = _readDouble(myTrip, [
          'currentLongitude',
          'currentLng',
          'lastLng',
          'longitude',
          'lng',
        ]);
        final speed = _readDouble(myTrip, [
              'currentSpeedKmh',
              'speedKmh',
              'speed',
            ]) ??
            30.0;

        if (lat != null && lng != null) {
          _updateBusLocation(LatLng(lat, lng), speed);
        }
      }
    } catch (e) {
      debugPrint('Error fetching initial location: $e');
    }
  }

  Future<void> _fetchActiveBuses({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() {
        _isLoadingActiveBuses = true;
        _activeBusesError = null;
      });
    }

    try {
      final trips = await _fetchActiveTrips();
      final nextActiveBuses = <String, Map<String, dynamic>>{};
      for (final trip in trips) {
        if (trip is! Map) continue;
        final id = _tripIdFromTrip(trip);
        if (id == null) continue;
        nextActiveBuses[id] = Map<String, dynamic>.from(trip);
      }

      if (!mounted) return;
      setState(() {
        _activeBuses
          ..clear()
          ..addAll(nextActiveBuses);
        if (_selectedActiveTripId != null &&
            !_activeBuses.containsKey(_selectedActiveTripId)) {
          _selectedActiveTripId = null;
        }
        _isLoadingActiveBuses = false;
        _activeBusesError = null;
        _syncDiscoveryBusMarkers();
        _syncSelectedRouteOverlay();
      });

      _joinActiveTripRooms();
      _fitCameraToLiveLocations();
    } catch (e) {
      debugPrint('Error fetching active buses: $e');
      if (mounted) {
        setState(() {
          _isLoadingActiveBuses = false;
          _activeBusesError = 'Could not load active buses';
        });
      }
    }
  }

  double? _readDouble(Map<dynamic, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value is num) return value.toDouble();
      if (value is String) {
        final parsed = double.tryParse(value);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  LatLng? _latLngFromStop(Map<String, dynamic>? stop) {
    if (stop == null) return null;
    final lat = _readDouble(stop, ['lat', 'latitude']);
    final lng = _readDouble(stop, ['lng', 'longitude']);
    if (lat == null || lng == null) return null;
    if (lat == 0 && lng == 0) return null;
    return LatLng(lat, lng);
  }

  String? _stopIdFromStop(Map<String, dynamic>? stop) {
    return stop?['id']?.toString() ?? stop?['stopId']?.toString();
  }

  List<Map<String, dynamic>> _routeStopsForCurrentJourney() {
    final stops = _stopsForRoute(routeId);
    if (stops.isEmpty) return [];

    final fromId = _stopIdFromStop(fromStop);
    final toId = _stopIdFromStop(toStop);
    final fromIndex = fromId == null
        ? -1
        : stops.indexWhere((s) => s['id']?.toString() == fromId);
    final toIndex = toId == null
        ? -1
        : stops.indexWhere((s) => s['id']?.toString() == toId);

    if (fromIndex >= 0 && toIndex >= 0 && fromIndex <= toIndex) {
      return stops.sublist(fromIndex, toIndex + 1);
    }

    return stops;
  }

  void _drawPolyline() {
    final from = _latLngFromStop(fromStop);
    final to = _latLngFromStop(toStop);
    if (from == null || to == null) return;

    final routePoints = _routeStopsForCurrentJourney()
        .map((stop) => _latLngFromStop(stop))
        .whereType<LatLng>()
        .toList();
    _polylineCoordinates = routePoints.length >= 2 ? routePoints : [from, to];

    setState(() {
      _polylines.add(Polyline(
        polylineId: const PolylineId('route'),
        color: primaryBlue,
        width: 5,
        points: _polylineCoordinates,
      ));
    });
  }

  Future<void> _startUserLocationTracking() async {
    try {
      final locationEnabled = await Geolocator.isLocationServiceEnabled();
      if (!locationEnabled) return;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      final currentPosition = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      _updateUserLocation(
        LatLng(currentPosition.latitude, currentPosition.longitude),
      );

      _userLocationStream?.cancel();
      _userLocationStream = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).listen((position) {
        _updateUserLocation(LatLng(position.latitude, position.longitude));
      });
    } catch (e) {
      debugPrint('Error tracking user location: $e');
    }
  }

  void _connectSocket() {
    final socketUrl = BackendClient.lastSuccessfulBaseUrl ?? SOCKET_URL;
    _socket = IO.io(
      socketUrl,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .build(),
    );

    _socket!.connect();

    _socket!.onConnect((_) {
      debugPrint('Socket connected');
      if (_isDiscoveryMode) {
        _joinedTripRooms.clear();
        _joinActiveTripRooms();
      } else {
        _socket!.emit('join-trip', {'tripSessionId': tripSessionId});
      }
    });

    _socket!.on('location_update', _handleLocationEvent);
    _socket!.on('location', _handleLocationEvent);

    _socket!.on('journey_ended', (_) {
      if (_isDiscoveryMode) {
        unawaited(_fetchActiveBuses(showLoading: false));
      } else {
        _showJourneyEndedDialog();
      }
    });
  }

  void _handleLocationEvent(dynamic data) {
    if (data is! Map) return;

    final lat = _readDouble(data, [
      'latitude',
      'lat',
      'currentLatitude',
      'lastLat',
    ]);
    final lng = _readDouble(data, [
      'longitude',
      'lng',
      'currentLongitude',
      'lastLng',
    ]);
    if (lat == null || lng == null) return;

    final speed = _readDouble(data, [
          'speedKmh',
          'speed',
          'currentSpeedKmh',
        ]) ??
        30.0;

    if (_isDiscoveryMode) {
      final tripId = _tripIdFromTrip(data);
      if (tripId == null) return;

      setState(() {
        final existing = _activeBuses[tripId] ?? <String, dynamic>{};
        _activeBuses[tripId] = {
          ...existing,
          ...Map<String, dynamic>.from(data),
          'tripSessionId': tripId,
          'currentLatitude': lat,
          'currentLongitude': lng,
          'currentSpeedKmh': speed,
        };
        _syncDiscoveryBusMarkers();
        _syncSelectedRouteOverlay();
      });
      _fitCameraToLiveLocations();
      return;
    }

    _updateBusLocation(LatLng(lat, lng), speed);
  }

  void _updateBusLocation(LatLng newLoc, double speedKmh) {
    if (!mounted) return;
    setState(() {
      _busLocation = newLoc;
      _markers.removeWhere((m) => m.markerId == const MarkerId('bus'));
      _markers.add(Marker(
        markerId: const MarkerId('bus'),
        position: newLoc,
        infoWindow: InfoWindow(title: busPlate ?? 'Live Bus'),
        icon: _busIcon ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ));

      if (fromStop != null) {
        final from = _latLngFromStop(fromStop);
        if (from != null) {
          _etaMins = ETAService.calculateETA(newLoc.latitude, newLoc.longitude,
              from.latitude, from.longitude, speedKmh);
        }
      }
      if (toStop != null) {
        final to = _latLngFromStop(toStop);
        if (to != null) {
          _journeyMins = ETAService.calculateETA(newLoc.latitude,
              newLoc.longitude, to.latitude, to.longitude, speedKmh);
        }
      }
    });

    _fitCameraToLiveLocations();
  }

  void _updateUserLocation(LatLng newLoc) {
    if (!mounted) return;
    setState(() {
      _userLocation = newLoc;
      _markers.removeWhere((m) => m.markerId == const MarkerId('user'));
      _markers.add(Marker(
        markerId: const MarkerId('user'),
        position: newLoc,
        infoWindow: const InfoWindow(title: 'You are here'),
        icon: _userIcon ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        zIndexInt: 4,
      ));
    });

    _fitCameraToLiveLocations();
  }

  String? _tripIdFromTrip(Map<dynamic, dynamic> trip) {
    return trip['tripSessionId']?.toString() ?? trip['id']?.toString();
  }

  LatLng? _latLngFromTrip(Map<dynamic, dynamic> trip) {
    final lat = _readDouble(trip, [
      'currentLatitude',
      'currentLat',
      'lastLat',
      'latitude',
      'lat',
    ]);
    final lng = _readDouble(trip, [
      'currentLongitude',
      'currentLng',
      'lastLng',
      'longitude',
      'lng',
    ]);
    if (lat == null || lng == null) return null;
    if (lat == 0 && lng == 0) return null;
    return LatLng(lat, lng);
  }

  String _busLabel(Map<dynamic, dynamic> bus) {
    return bus['plateNumber']?.toString() ??
        bus['busPlate']?.toString() ??
        bus['bus']?['plateNumber']?.toString() ??
        'Live Bus';
  }

  String _busSubtitle(Map<dynamic, dynamic> bus) {
    final routeNumber = bus['routeNumber']?.toString() ??
        bus['bus']?['route']?['routeNumber']?.toString();
    final name = bus['routeName']?.toString() ??
        bus['bus']?['route']?['name']?.toString() ??
        'Active route';
    return routeNumber == null ? name : 'Route $routeNumber - $name';
  }

  String? _routeIdFromBus(Map<dynamic, dynamic> bus) {
    return bus['routeId']?.toString() ??
        bus['bus']?['routeId']?.toString() ??
        bus['bus']?['route']?['id']?.toString();
  }

  String? _routeNameFromBus(Map<dynamic, dynamic> bus) {
    return bus['routeName']?.toString() ??
        bus['bus']?['route']?['name']?.toString();
  }

  List<Map<String, dynamic>> _stopsForRoute(String? routeId) {
    if (routeId == null) return [];
    final stops = _allStops
        .where((stop) => stop['routeId']?.toString() == routeId)
        .toList();
    stops.sort((a, b) {
      final aSequence = (a['sequence'] as num?)?.toInt() ?? 0;
      final bSequence = (b['sequence'] as num?)?.toInt() ?? 0;
      return aSequence.compareTo(bSequence);
    });
    return stops;
  }

  List<Map<String, dynamic>> _stopsForBusRoute(Map<dynamic, dynamic> bus) {
    final stops = _stopsForRoute(_routeIdFromBus(bus));
    final routeName = _routeNameFromBus(bus);
    if (stops.length < 2 || routeName == null || !routeName.contains(' to ')) {
      return stops;
    }

    final parts = routeName.split(' to ');
    if (parts.length != 2) return stops;

    final startName = parts[0].trim().toLowerCase();
    final endName = parts[1].trim().toLowerCase();
    final startIndex = stops.indexWhere(
      (stop) => stop['name']?.toString().toLowerCase() == startName,
    );
    final endIndex = stops.lastIndexWhere(
      (stop) => stop['name']?.toString().toLowerCase() == endName,
    );

    if (startIndex >= 0 && endIndex >= startIndex) {
      return stops.sublist(startIndex, endIndex + 1);
    }

    return stops;
  }

  double? _distanceKmFromUser(LatLng busLocation) {
    final user = _userLocation;
    if (user == null) return null;
    return ETAService.haversineKm(
      user.latitude,
      user.longitude,
      busLocation.latitude,
      busLocation.longitude,
    );
  }

  List<Map<String, dynamic>> _locatedActiveBuses() {
    final buses = _activeBuses.values
        .where((bus) => _latLngFromTrip(bus) != null)
        .map((bus) => Map<String, dynamic>.from(bus))
        .toList();

    buses.sort((a, b) {
      final aLocation = _latLngFromTrip(a);
      final bLocation = _latLngFromTrip(b);
      final aDistance =
          aLocation == null ? double.infinity : _distanceKmFromUser(aLocation);
      final bDistance =
          bLocation == null ? double.infinity : _distanceKmFromUser(bLocation);
      return (aDistance ?? double.infinity)
          .compareTo(bDistance ?? double.infinity);
    });

    return buses;
  }

  LatLng? _firstLocatedActiveBusLocation() {
    for (final bus in _activeBuses.values) {
      final location = _latLngFromTrip(bus);
      if (location != null) return location;
    }
    return null;
  }

  void _joinActiveTripRooms() {
    final socket = _socket;
    if (socket == null || socket.connected != true) return;

    for (final tripId in _activeBuses.keys) {
      if (_joinedTripRooms.add(tripId)) {
        socket.emit('join-trip', {'tripSessionId': tripId});
      }
    }
  }

  void _syncDiscoveryBusMarkers() {
    _markers.removeWhere((m) => m.markerId.value.startsWith('active-bus-'));
    for (final entry in _activeBuses.entries) {
      final location = _latLngFromTrip(entry.value);
      if (location == null) continue;
      final isSelected = entry.key == _selectedActiveTripId;

      _markers.add(Marker(
        markerId: MarkerId('active-bus-${entry.key}'),
        position: location,
        infoWindow: InfoWindow(
          title: _busLabel(entry.value),
          snippet: _busSubtitle(entry.value),
        ),
        onTap: () => _selectActiveBus(entry.key),
        zIndex: isSelected ? 3 : 2,
        icon: (isSelected ? _selectedBusIcon : _busIcon) ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ));
    }
  }

  void _selectActiveBus(String tripId) {
    final bus = _activeBuses[tripId];
    if (bus == null) return;

    setState(() {
      _selectedActiveTripId = _selectedActiveTripId == tripId ? null : tripId;
      _syncDiscoveryBusMarkers();
      _syncSelectedRouteOverlay();
    });

    _fitCameraToSelectedBusRoute();
  }

  void _syncSelectedRouteOverlay() {
    _markers.removeWhere((m) => m.markerId.value.startsWith('route-stop-'));
    _polylines.removeWhere(
      (p) => p.polylineId == const PolylineId('selected-active-route'),
    );

    final selectedBus = _selectedActiveTripId == null
        ? null
        : _activeBuses[_selectedActiveTripId];
    final routeStops = selectedBus == null
        ? <Map<String, dynamic>>[]
        : _stopsForBusRoute(selectedBus);
    final routePoints = routeStops
        .map((stop) => _latLngFromStop(stop))
        .whereType<LatLng>()
        .toList();

    if (routePoints.length >= 2) {
      _polylines.add(Polyline(
        polylineId: const PolylineId('selected-active-route'),
        color: busOrange,
        width: 7,
        points: routePoints,
        patterns: [PatternItem.dash(24), PatternItem.gap(8)],
      ));
    }

    for (final stop in routeStops) {
      final location = _latLngFromStop(stop);
      if (location == null) continue;
      final stopId = stop['id']?.toString() ??
          '${location.latitude}-${location.longitude}';
      _markers.add(Marker(
        markerId: MarkerId('route-stop-$stopId'),
        position: location,
        infoWindow: InfoWindow(title: stop['name']?.toString() ?? 'Bus stop'),
        icon: (stop == routeStops.first || stop == routeStops.last
                ? _terminalStopIcon
                : _stopIcon) ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        zIndex: 1,
      ));
    }
  }

  void _fitCameraToSelectedBusRoute() {
    final selectedTripId = _selectedActiveTripId;
    if (selectedTripId == null) {
      _fitCameraToLiveLocations();
      return;
    }

    final selectedBus = _activeBuses[selectedTripId];
    final selectedLocation =
        selectedBus == null ? null : _latLngFromTrip(selectedBus);
    final routePoints = selectedBus == null
        ? <LatLng>[]
        : _stopsForBusRoute(selectedBus)
            .map(_latLngFromStop)
            .whereType<LatLng>()
            .toList();

    final points = <LatLng>[
      if (selectedLocation != null) selectedLocation,
      ...routePoints,
      if (_userLocation != null) _userLocation!,
    ];

    _fitCameraToPoints(points, padding: 110);
  }

  void _fitCameraToLiveLocations() {
    final selectedBus = _selectedActiveTripId == null
        ? null
        : _activeBuses[_selectedActiveTripId];
    final selectedBusLocation =
        selectedBus == null ? null : _latLngFromTrip(selectedBus);
    final points = <LatLng>[
      ..._polylineCoordinates,
      if (_userLocation != null) _userLocation!,
      if (_busLocation != null) _busLocation!,
      if (_isDiscoveryMode && _selectedActiveTripId == null)
        ..._activeBuses.values.map(_latLngFromTrip).whereType<LatLng>(),
      if (selectedBusLocation != null) selectedBusLocation,
      if (selectedBus != null)
        ..._stopsForBusRoute(selectedBus)
            .map(_latLngFromStop)
            .whereType<LatLng>(),
    ];

    _fitCameraToPoints(points);
  }

  void _fitCameraToPoints(List<LatLng> points, {double padding = 90}) {
    final controller = _mapController;
    if (controller == null || points.isEmpty) return;

    if (points.length == 1) {
      controller.animateCamera(CameraUpdate.newLatLngZoom(points.first, 15));
      return;
    }

    double minLat = points.first.latitude;
    double maxLat = points.first.latitude;
    double minLng = points.first.longitude;
    double maxLng = points.first.longitude;

    for (final point in points.skip(1)) {
      if (point.latitude < minLat) minLat = point.latitude;
      if (point.latitude > maxLat) maxLat = point.latitude;
      if (point.longitude < minLng) minLng = point.longitude;
      if (point.longitude > maxLng) maxLng = point.longitude;
    }

    if (minLat == maxLat && minLng == maxLng) {
      controller.animateCamera(CameraUpdate.newLatLngZoom(points.first, 15));
      return;
    }

    controller.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(minLat, minLng),
          northeast: LatLng(maxLat, maxLng),
        ),
        padding,
      ),
    );
  }

  void _showJourneyEndedDialog() {
    showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
              title: Text('Journey Ended',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
              content: Text('This bus journey has ended.',
                  style: GoogleFonts.inter()),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(context); // close dialog
                    Navigator.popUntil(
                        context, ModalRoute.withName('/passenger-home'));
                  },
                  child: Text('OK',
                      style: GoogleFonts.inter(
                          color: primaryBlue, fontWeight: FontWeight.bold)),
                )
              ],
            ));
  }

  @override
  void dispose() {
    _userLocationStream?.cancel();
    _activeBusesRefreshTimer?.cancel();
    _socket?.disconnect();
    _socket?.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Initial camera position centers on fromStop or a fallback
    final initialTarget = _isDiscoveryMode
        ? (_userLocation ??
            _firstLocatedActiveBusLocation() ??
            const LatLng(6.9271, 79.8612))
        : (_latLngFromStop(fromStop) ??
            _latLngFromStop(toStop) ??
            _busLocation ??
            const LatLng(6.9271, 79.8612));
    final initialCameraPos = CameraPosition(target: initialTarget, zoom: 14);

    return Scaffold(
      backgroundColor: bgWhite,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/images/buz_logo.png', width: 28, height: 28),
            const SizedBox(width: 8),
            Text(_isDiscoveryMode ? 'Track Buses' : 'Live Tracking',
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700, color: textDark)),
          ],
        ),
        backgroundColor: bgWhite,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: true,
        leading: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(
            margin: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: surfaceBlue,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.arrow_back_ios_new_rounded,
                color: textDark, size: 18),
          ),
        ),
      ),
      body: _isDiscoveryMode
          ? _buildDiscoveryMode(initialCameraPos)
          : Stack(
              children: [
                _buildMapLayer(
                  initialCameraPos,
                  const EdgeInsets.only(bottom: 250),
                ),

                // White rounded bottom panel covering roughly 35%
                DraggableScrollableSheet(
                  initialChildSize: 0.35,
                  minChildSize: 0.25,
                  maxChildSize: 0.5,
                  builder: (BuildContext context,
                      ScrollController scrollController) {
                    return Container(
                      decoration: BoxDecoration(
                        color: bgWhite,
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(24),
                          topRight: Radius.circular(24),
                        ),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black12,
                              blurRadius: 10,
                              spreadRadius: 0)
                        ],
                      ),
                      child: SingleChildScrollView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Drag handle
                            Center(
                              child: Container(
                                width: 40,
                                height: 4,
                                margin: const EdgeInsets.only(bottom: 16),
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade300,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),

                            // Route + Plate row
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        routeName ?? 'Loading Route...',
                                        style: GoogleFonts.poppins(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          color: textDark,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (busPlate != null) ...[
                                        const SizedBox(height: 2),
                                        Text(busPlate!,
                                            style: GoogleFonts.inter(
                                                fontSize: 13,
                                                color: textMuted)),
                                      ],
                                    ],
                                  ),
                                ),
                                // Live badge
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: successGreen.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: successGreen,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text('LIVE',
                                          style: GoogleFonts.inter(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: successGreen,
                                          )),
                                    ],
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 16),

                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                gradient: primaryGradient,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          fromStop != null
                                              ? 'Arriving at ${fromStop!["name"]}'
                                              : 'Calculating ETA...',
                                          style: GoogleFonts.inter(
                                            fontSize: 12,
                                            color:
                                                Colors.white.withOpacity(0.8),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          _etaMins > 0
                                              ? '~$_etaMins mins'
                                              : 'Arriving soon',
                                          style: GoogleFonts.poppins(
                                            fontSize: 26,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.schedule_rounded,
                                      color: Colors.white, size: 36),
                                ],
                              ),
                            ),

                            const SizedBox(height: 14),

                            // Info chips row
                            Row(
                              children: [
                                _infoChip(
                                  icon: Icons.route_rounded,
                                  label: 'Journey',
                                  value: toStop != null
                                      ? '$_journeyMins min'
                                      : '—',
                                  color: primaryBlue,
                                ),
                                const SizedBox(width: 10),
                                _infoChip(
                                  icon: Icons.payments_outlined,
                                  label: 'Fare',
                                  value:
                                      'LKR ${fare?.toStringAsFixed(0) ?? "0"}',
                                  color: successGreen,
                                ),
                              ],
                            ),

                            const SizedBox(height: 20),

                            // Safety button
                            Container(
                              width: double.infinity,
                              height: 52,
                              decoration: BoxDecoration(
                                gradient: _isBoardingConfirmed
                                    ? primaryGradient
                                    : null,
                                color:
                                    _isBoardingConfirmed ? null : surfaceBlue,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: ElevatedButton.icon(
                                onPressed: _isBoardingConfirmed
                                    ? () {
                                        Navigator.pushNamed(
                                            context, '/safety-dashboard');
                                      }
                                    : null,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.transparent,
                                  shadowColor: Colors.transparent,
                                  disabledBackgroundColor: Colors.transparent,
                                  disabledForegroundColor: textMuted,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12)),
                                  elevation: 0,
                                ),
                                icon: const Icon(Icons.security_rounded,
                                    color: Colors.white),
                                label: Text('Safety Dashboard',
                                    style: GoogleFonts.inter(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
    );
  }

  Widget _buildMapLayer(
    CameraPosition initialCameraPos,
    EdgeInsets mapPadding,
  ) {
    if (_showFallbackMap) {
      return _FallbackTrackingMap(
        fromStop: _latLngFromStop(fromStop),
        toStop: _latLngFromStop(toStop),
        busLocation: _busLocation,
        userLocation: _userLocation,
        activeBusLocations: _isDiscoveryMode
            ? _activeBuses.values
                .map(_latLngFromTrip)
                .whereType<LatLng>()
                .toList()
            : const [],
        routeName: _isDiscoveryMode ? 'Running buses nearby' : routeName,
        busPlate: busPlate,
      );
    }

    return GoogleMap(
      initialCameraPosition: initialCameraPos,
      markers: _markers,
      polylines: _polylines,
      myLocationEnabled: true,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      onMapCreated: (controller) {
        _mapController = controller;
        _fitCameraToLiveLocations();
      },
      padding: mapPadding,
    );
  }

  Widget _buildDiscoveryMode(CameraPosition initialCameraPos) {
    final activeBuses = _locatedActiveBuses();

    return Stack(
      children: [
        _buildMapLayer(
          initialCameraPos,
          const EdgeInsets.only(bottom: 260, top: 78),
        ),
        Positioned(
          top: 16,
          left: 16,
          right: 16,
          child: _buildDiscoverySearchBar(activeBuses.length),
        ),
        Positioned(
          left: 16,
          bottom: 276,
          child: _buildMapActionButton(
            icon: Icons.my_location_rounded,
            onTap: () {
              final location = _userLocation;
              if (location == null || _mapController == null) return;
              _mapController!.animateCamera(
                CameraUpdate.newLatLngZoom(location, 15),
              );
            },
          ),
        ),
        DraggableScrollableSheet(
          initialChildSize: 0.32,
          minChildSize: 0.22,
          maxChildSize: 0.58,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: bgWhite,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(color: Colors.black12, blurRadius: 12),
                ],
              ),
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Running buses around you',
                          style: GoogleFonts.poppins(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: textDark,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh',
                        onPressed: _isLoadingActiveBuses
                            ? null
                            : () => unawaited(_fetchActiveBuses()),
                        icon: const Icon(Icons.refresh_rounded),
                        color: primaryBlue,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    activeBuses.isEmpty
                        ? 'Buses appear here once drivers start live tracking.'
                        : '${activeBuses.length} active bus${activeBuses.length == 1 ? '' : 'es'} with live location',
                    style: GoogleFonts.inter(fontSize: 13, color: textMuted),
                  ),
                  const SizedBox(height: 16),
                  if (_isLoadingActiveBuses && activeBuses.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: primaryBlue,
                          strokeWidth: 2.5,
                        ),
                      ),
                    )
                  else if (_activeBusesError != null && activeBuses.isEmpty)
                    _buildDiscoveryMessage(
                      Icons.wifi_off_rounded,
                      _activeBusesError!,
                    )
                  else if (activeBuses.isEmpty)
                    _buildDiscoveryMessage(
                      Icons.directions_bus_filled_outlined,
                      'No running buses with location yet',
                    )
                  else
                    ...activeBuses.map(_buildActiveBusTile),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildDiscoverySearchBar(int activeCount) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(Icons.search_rounded, color: textMuted),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Find a bus near me',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: textDark,
                    ),
                  ),
                  Text(
                    activeCount == 0
                        ? 'Waiting for live buses'
                        : '$activeCount live on the map',
                    style: GoogleFonts.inter(fontSize: 12, color: textMuted),
                  ),
                ],
              ),
            ),
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                gradient: primaryGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child:
                  const Icon(Icons.tune_rounded, color: Colors.white, size: 18),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMapActionButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: bgWhite,
      borderRadius: BorderRadius.circular(14),
      elevation: 4,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 46,
          height: 46,
          child: Icon(icon, color: primaryBlue, size: 22),
        ),
      ),
    );
  }

  Widget _buildDiscoveryMessage(IconData icon, String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Icon(icon, color: textMuted.withOpacity(0.55), size: 38),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              color: textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveBusTile(Map<String, dynamic> bus) {
    final tripId = _tripIdFromTrip(bus);
    final isSelected = tripId != null && tripId == _selectedActiveTripId;
    final routeStops = _stopsForBusRoute(bus);
    final location = _latLngFromTrip(bus);
    final distance = location == null ? null : _distanceKmFromUser(location);
    final speed = _readDouble(bus, ['currentSpeedKmh', 'speedKmh', 'speed']);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected ? primaryBlue : primaryBlue.withOpacity(0.10),
          width: isSelected ? 1.6 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isSelected
                ? primaryBlue.withOpacity(0.12)
                : Colors.black.withOpacity(0.03),
            blurRadius: isSelected ? 18 : 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: location == null
            ? null
            : () {
                if (tripId != null) _selectActiveBus(tripId);
              },
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: isSelected
                        ? const LinearGradient(
                            colors: [busOrange, warningAmber],
                          )
                        : primaryGradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.directions_bus_filled_rounded,
                      color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _busLabel(bus),
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: textDark,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _busSubtitle(bus),
                        style:
                            GoogleFonts.inter(fontSize: 12, color: textMuted),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      distance == null
                          ? '-- km'
                          : '${distance.toStringAsFixed(distance < 10 ? 1 : 0)} km',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: primaryBlue,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      speed == null
                          ? (isSelected ? 'EXPANDED' : 'LIVE')
                          : '${speed.toStringAsFixed(0)} km/h',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: successGreen,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (isSelected) ...[
              const SizedBox(height: 14),
              Container(height: 1, color: surfaceBlue),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _expandedBusMetric(
                      Icons.alt_route_rounded,
                      '${routeStops.length} stops',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _expandedBusMetric(
                      Icons.near_me_rounded,
                      distance == null
                          ? 'Live now'
                          : '${distance.toStringAsFixed(distance < 10 ? 1 : 0)} km away',
                    ),
                  ),
                ],
              ),
              if (routeStops.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  '${routeStops.first['name']} to ${routeStops.last['name']}',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: textDark,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Route highlighted on map with bus stops',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _expandedBusMetric(IconData icon, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: surfaceBlue,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: primaryBlue, size: 17),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.inter(
                color: textDark,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoChip({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: bgWhite,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.15)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: textMuted,
                      fontWeight: FontWeight.w500,
                    )),
                Text(value,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: color,
                    )),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FallbackTrackingMap extends StatelessWidget {
  final LatLng? fromStop;
  final LatLng? toStop;
  final LatLng? busLocation;
  final LatLng? userLocation;
  final List<LatLng> activeBusLocations;
  final String? routeName;
  final String? busPlate;

  const _FallbackTrackingMap({
    required this.fromStop,
    required this.toStop,
    required this.busLocation,
    required this.userLocation,
    this.activeBusLocations = const [],
    required this.routeName,
    required this.busPlate,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFEFF5F7),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _FallbackMapPainter(
                fromStop: fromStop,
                toStop: toStop,
                busLocation: busLocation,
                userLocation: userLocation,
                activeBusLocations: activeBusLocations,
              ),
            ),
          ),
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.92),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    const Icon(Icons.map_outlined,
                        color: primaryBlue, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            routeName ?? 'Live route',
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: textDark,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Offline map view${busPlate == null ? '' : ' - $busPlate'}',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: textMuted,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FallbackMapPainter extends CustomPainter {
  final LatLng? fromStop;
  final LatLng? toStop;
  final LatLng? busLocation;
  final LatLng? userLocation;
  final List<LatLng> activeBusLocations;

  _FallbackMapPainter({
    required this.fromStop,
    required this.toStop,
    required this.busLocation,
    required this.userLocation,
    required this.activeBusLocations,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final points = <LatLng>[
      if (fromStop != null) fromStop!,
      if (toStop != null) toStop!,
      if (busLocation != null) busLocation!,
      if (userLocation != null) userLocation!,
      ...activeBusLocations,
    ];

    _paintBackground(canvas, size);
    if (points.isEmpty) {
      _paintEmptyState(canvas, size);
      return;
    }

    final projected = _project(points, size);
    final pointByValue = <LatLng, Offset>{};
    for (var i = 0; i < points.length; i++) {
      pointByValue[points[i]] = projected[i];
    }

    final routePaint = Paint()
      ..color = primaryBlue
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;

    final fromOffset = fromStop == null ? null : pointByValue[fromStop!];
    final toOffset = toStop == null ? null : pointByValue[toStop!];
    if (fromOffset != null && toOffset != null) {
      canvas.drawLine(fromOffset, toOffset, routePaint);
    }

    if (fromOffset != null) {
      _drawMarker(canvas, fromOffset, successGreen, Icons.trip_origin, 'FROM');
    }
    if (toOffset != null) {
      _drawMarker(canvas, toOffset, sosRed, Icons.location_on, 'TO');
    }
    if (userLocation != null && pointByValue[userLocation!] != null) {
      _drawMarker(
        canvas,
        pointByValue[userLocation!]!,
        successGreen,
        Icons.person_pin_circle,
        'YOU',
      );
    }
    if (busLocation != null && pointByValue[busLocation!] != null) {
      _drawMarker(
        canvas,
        pointByValue[busLocation!]!,
        primaryBlue,
        Icons.directions_bus,
        'BUS',
      );
    }
    for (final activeBus in activeBusLocations) {
      final offset = pointByValue[activeBus];
      if (offset == null) continue;
      _drawMarker(
        canvas,
        offset,
        primaryBlue,
        Icons.directions_bus,
        'BUS',
      );
    }
  }

  void _paintBackground(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.45)
      ..strokeWidth = 1;
    for (double x = -size.height; x < size.width; x += 56) {
      canvas.drawLine(
          Offset(x, 0), Offset(x + size.height, size.height), paint);
    }
    for (double x = 0; x < size.width + size.height; x += 72) {
      canvas.drawLine(
          Offset(x, 0), Offset(x - size.height, size.height), paint);
    }
  }

  void _paintEmptyState(Canvas canvas, Size size) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: 'Waiting for live location...',
        style: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: textMuted,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width - 48);
    textPainter.paint(
      canvas,
      Offset((size.width - textPainter.width) / 2, size.height * 0.34),
    );
  }

  List<Offset> _project(List<LatLng> points, Size size) {
    final minLat = points.map((p) => p.latitude).reduce(math.min);
    final maxLat = points.map((p) => p.latitude).reduce(math.max);
    final minLng = points.map((p) => p.longitude).reduce(math.min);
    final maxLng = points.map((p) => p.longitude).reduce(math.max);
    final latSpan = math.max(maxLat - minLat, 0.002);
    final lngSpan = math.max(maxLng - minLng, 0.002);
    final padX = size.width * 0.14;
    final topPad = size.height * 0.14;
    final bottomPad = size.height * 0.44;
    final usableWidth = math.max(size.width - (padX * 2), 1);
    final usableHeight = math.max(size.height - topPad - bottomPad, 1);

    return points.map((point) {
      final x = padX + ((point.longitude - minLng) / lngSpan) * usableWidth;
      final y = topPad + ((maxLat - point.latitude) / latSpan) * usableHeight;
      return Offset(x, y);
    }).toList();
  }

  void _drawMarker(
    Canvas canvas,
    Offset center,
    Color color,
    IconData icon,
    String label,
  ) {
    final shadow = Paint()
      ..color = Colors.black.withOpacity(0.12)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawCircle(center.translate(0, 3), 20, shadow);

    canvas.drawCircle(center, 19, Paint()..color = Colors.white);
    canvas.drawCircle(center, 15, Paint()..color = color);

    final iconPainter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 18,
          color: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    iconPainter.paint(
      canvas,
      center - Offset(iconPainter.width / 2, iconPainter.height / 2),
    );

    final labelPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: GoogleFonts.inter(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final labelOffset = Offset(
      center.dx - labelPainter.width / 2,
      center.dy + 23,
    );
    labelPainter.paint(canvas, labelOffset);
  }

  @override
  bool shouldRepaint(covariant _FallbackMapPainter oldDelegate) {
    return oldDelegate.fromStop != fromStop ||
        oldDelegate.toStop != toStop ||
        oldDelegate.busLocation != busLocation ||
        oldDelegate.userLocation != userLocation ||
        oldDelegate.activeBusLocations != activeBusLocations;
  }
}
