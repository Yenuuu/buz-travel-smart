import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:google_fonts/google_fonts.dart';

import '../../constants.dart';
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

  // BitmapDescriptor for custom marker
  BitmapDescriptor? _busIcon;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (tripSessionId == null) {
      final args =
          ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      if (args != null) {
        tripSessionId = args['tripSessionId'];
        busPlate = args['busPlate'];
        routeName = args['routeName'];
        fromStop = args['fromStop'];
        toStop = args['toStop'];
        fare = args['fare']?.toDouble();
        _isBoardingConfirmed = args['isBoardingConfirmed'] ?? false;

        _initScreen();
      }
    }
  }

  Future<void> _initScreen() async {
    await _loadBusIcon();
    _setStopMarkers();
    await _fetchInitialBusLocation();
    _drawPolyline();
    await _startUserLocationTracking();
    _connectSocket();
  }

  Future<void> _loadBusIcon() async {
    // In a real app we'd load a custom asset. Using default with azure hue for now to match the "blue bus icon" instruction as close as we can natively.
    _busIcon = BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);
  }

  void _setStopMarkers() {
    if (fromStop != null && toStop != null) {
      setState(() {
        _markers.add(Marker(
          markerId: const MarkerId('fromStop'),
          position: LatLng(fromStop!['lat'], fromStop!['lng']),
          infoWindow: InfoWindow(title: fromStop!['name']),
          icon:
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        ));
        _markers.add(Marker(
          markerId: const MarkerId('toStop'),
          position: LatLng(toStop!['lat'], toStop!['lng']),
          infoWindow: InfoWindow(title: toStop!['name']),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        ));
      });
    }
  }

  Future<void> _fetchInitialBusLocation() async {
    try {
      final response = await http.get(Uri.parse('$BASE_URL/api/trips/active'));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final trips = data is List ? data : (data['data'] ?? []);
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
      }
    } catch (e) {
      debugPrint('Error fetching initial location: $e');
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

  void _drawPolyline() {
    if (fromStop == null || toStop == null) return;

    // In a fully integrated app we would query the Google Directions API here.
    // For now we draw a direct line between the stops to fulfill the polyline requirement.
    _polylineCoordinates = [
      LatLng(fromStop!['lat'], fromStop!['lng']),
      LatLng(toStop!['lat'], toStop!['lng']),
    ];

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
    _socket = IO.io(
        BASE_URL,
        IO.OptionBuilder()
            .setTransports(['websocket'])
            .disableAutoConnect()
            .build());

    _socket!.connect();

    _socket!.onConnect((_) {
      debugPrint('Socket connected');
      _socket!.emit('join-trip', {'tripSessionId': tripSessionId});
    });

    _socket!.on('location_update', _handleLocationEvent);
    _socket!.on('location', _handleLocationEvent);

    _socket!.on('journey_ended', (_) {
      _showJourneyEndedDialog();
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
        _etaMins = ETAService.calculateETA(newLoc.latitude, newLoc.longitude,
            fromStop!['lat'], fromStop!['lng'], speedKmh);
      }
      if (toStop != null) {
        _journeyMins = ETAService.calculateETA(newLoc.latitude,
            newLoc.longitude, toStop!['lat'], toStop!['lng'], speedKmh);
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
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueYellow),
      ));
    });

    _fitCameraToLiveLocations();
  }

  void _fitCameraToLiveLocations() {
    final controller = _mapController;
    if (controller == null) return;

    final points = <LatLng>[
      if (_userLocation != null) _userLocation!,
      if (_busLocation != null) _busLocation!,
    ];

    if (points.isEmpty) return;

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
        90,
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
    _socket?.disconnect();
    _socket?.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Initial camera position centers on fromStop or a fallback
    final initialCameraPos = fromStop != null
        ? CameraPosition(
            target: LatLng(fromStop!['lat'], fromStop!['lng']), zoom: 14)
        : const CameraPosition(target: LatLng(6.9271, 79.8612), zoom: 12);

    return Scaffold(
      backgroundColor: bgWhite,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/images/buz_logo.png', width: 28, height: 28),
            const SizedBox(width: 8),
            Text('Live Tracking',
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
            child: const Icon(Icons.arrow_back_ios_new_rounded,
                color: textDark, size: 18),
          ),
        ),
      ),
      body: tripSessionId == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: primaryBlue.withOpacity(0.05),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.location_searching_rounded,
                        size: 48, color: primaryBlue.withOpacity(0.5)),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Trip Session Not Found',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: textDark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'We couldn\'t find a valid trip session to track.',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      color: textMuted,
                    ),
                  ),
                  const SizedBox(height: 32),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryBlue,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 12),
                    ),
                    child: Text(
                      'Go Back',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : Stack(
              children: [
                // Google Map filling Background
                GoogleMap(
                  initialCameraPosition: initialCameraPos,
                  markers: _markers,
                  polylines: _polylines,
                  myLocationEnabled: true,
                  onMapCreated: (controller) {
                    _mapController = controller;
                    _fitCameraToLiveLocations();
                  },
                  // Pad bottom so the Google logo and markers aren't hidden by the sheet
                  padding: const EdgeInsets.only(bottom: 250),
                ),

                // White rounded bottom panel covering roughly 35%
                DraggableScrollableSheet(
                  initialChildSize: 0.35,
                  minChildSize: 0.25,
                  maxChildSize: 0.5,
                  builder: (BuildContext context,
                      ScrollController scrollController) {
                    return Container(
                      decoration: const BoxDecoration(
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

                            // ETA — large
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
                                color: _isBoardingConfirmed
                                    ? null
                                    : Colors.grey.shade200,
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
