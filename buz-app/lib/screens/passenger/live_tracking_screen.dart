import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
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
  LatLng? _busLocation;
  int _etaMins = 0;
  int _journeyMins = 0;
  List<LatLng> _polylineCoordinates = [];
  final Set<Polyline> _polylines = {};
  final Set<Marker> _markers = {};
  
  // BitmapDescriptor for custom marker
  BitmapDescriptor? _busIcon;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (tripSessionId == null) {
      final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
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
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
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
          (t) => t['id'] == tripSessionId || t['tripSessionId'] == tripSessionId, 
          orElse: () => null
        );
        
        if (myTrip != null && myTrip['lastLat'] != null && myTrip['lastLng'] != null) {
          _updateBusLocation(LatLng(myTrip['lastLat'].toDouble(), myTrip['lastLng'].toDouble()), 30.0);
        }
      }
    } catch (e) {
      debugPrint('Error fetching initial location: $e');
    }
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
      _polylines.add(
        Polyline(
          polylineId: const PolylineId('route'),
          color: primaryBlue,
          width: 5,
          points: _polylineCoordinates,
        )
      );
    });
  }

  void _connectSocket() {
    _socket = IO.io(BASE_URL, IO.OptionBuilder()
      .setTransports(['websocket'])
      .disableAutoConnect()
      .build());

    _socket!.connect();

    _socket!.onConnect((_) {
      debugPrint('Socket connected');
      _socket!.emit('join-trip', {'tripSessionId': tripSessionId});
    });

    _socket!.on('location', (data) {
      if (data != null && data['lat'] != null && data['lng'] != null) {
        final speed = data['speed']?.toDouble() ?? 30.0;
        _updateBusLocation(LatLng(data['lat'].toDouble(), data['lng'].toDouble()), speed);
      }
    });

    _socket!.on('journey_ended', (_) {
      _showJourneyEndedDialog();
    });
  }

  void _updateBusLocation(LatLng newLoc, double speedKmh) {
    if (!mounted) return;
    setState(() {
      _busLocation = newLoc;
      
      _markers.removeWhere((m) => m.markerId == const MarkerId('bus'));
      _markers.add(Marker(
        markerId: const MarkerId('bus'),
        position: newLoc,
        icon: _busIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ));

      if (fromStop != null) {
        _etaMins = ETAService.calculateETA(newLoc.latitude, newLoc.longitude, fromStop!['lat'], fromStop!['lng'], speedKmh);
      }
      if (toStop != null) {
        _journeyMins = ETAService.calculateETA(newLoc.latitude, newLoc.longitude, toStop!['lat'], toStop!['lng'], speedKmh);
      }
    });

    if (_mapController != null) {
      _mapController!.animateCamera(CameraUpdate.newLatLng(newLoc));
    }
  }

  void _showJourneyEndedDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text('Journey Ended', style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Text('This bus journey has ended.', style: GoogleFonts.inter()),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context); // close dialog
              Navigator.popUntil(context, ModalRoute.withName('/passenger-home'));
            },
            child: Text('OK', style: GoogleFonts.inter(color: primaryBlue, fontWeight: FontWeight.bold)),
          )
        ],
      )
    );
  }

  @override
  void dispose() {
    _socket?.disconnect();
    _socket?.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Initial camera position centers on fromStop or a fallback
    final initialCameraPos = fromStop != null 
        ? CameraPosition(target: LatLng(fromStop!['lat'], fromStop!['lng']), zoom: 14)
        : const CameraPosition(target: LatLng(6.9271, 79.8612), zoom: 12); 

    return Scaffold(
      backgroundColor: bgWhite,
      appBar: AppBar(
        title: Text('Live Tracking', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
        backgroundColor: bgWhite,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: true,
      ),
      body: tripSessionId == null 
        ? Center(child: Text("Waiting for tracking data...", style: GoogleFonts.inter()))
        : Stack(
            children: [
              // Google Map filling Background
              GoogleMap(
                initialCameraPosition: initialCameraPos,
                markers: _markers,
                polylines: _polylines,
                myLocationEnabled: true,
                onMapCreated: (controller) => _mapController = controller,
                // Pad bottom so the Google logo and markers aren't hidden by the sheet
                padding: const EdgeInsets.only(bottom: 250), 
              ),

              // White rounded bottom panel covering roughly 35%
              DraggableScrollableSheet(
                initialChildSize: 0.35,
                minChildSize: 0.25,
                maxChildSize: 0.5,
                builder: (BuildContext context, ScrollController scrollController) {
                  return Container(
                    decoration: const BoxDecoration(
                      color: bgWhite,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(24),
                        topRight: Radius.circular(24),
                      ),
                      boxShadow: [
                        BoxShadow(color: Colors.black12, blurRadius: 10, spreadRadius: 0)
                      ],
                    ),
                    child: SingleChildScrollView(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Container(
                              width: 40,
                              height: 5,
                              decoration: BoxDecoration(
                                color: Colors.grey[300],
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(routeName ?? 'Loading Route...', 
                                style: GoogleFonts.poppins(
                                  fontSize: 20, 
                                  fontWeight: FontWeight.bold, 
                                  color: primaryBlue
                                )),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.grey[200],
                                  borderRadius: BorderRadius.circular(8)
                                ),
                                child: Text(busPlate ?? '...',
                                  style: GoogleFonts.inter(
                                    fontSize: 14, 
                                    fontWeight: FontWeight.w600, 
                                    color: textMuted
                                  )),
                              )
                            ],
                          ),
                          const SizedBox(height: 16),
                          
                          Text(
                            fromStop != null ? 'Arriving at ${fromStop!['name']} in ~$_etaMins mins' : 'Calculating ETA...',
                            style: GoogleFonts.inter(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: primaryBlue,
                            ),
                          ),
                          const SizedBox(height: 8),
                          
                          Text(
                            toStop != null ? 'Journey to ${toStop!['name']} ≈ $_journeyMins mins' : 'Calculating journey time...',
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              color: textDark,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Divider(),
                          const SizedBox(height: 16),
                          
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Fare', style: GoogleFonts.inter(fontSize: 16, color: textMuted)),
                              Text('LKR ${fare?.toStringAsFixed(2) ?? "0.00"}', 
                                style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.bold, color: textDark)),
                            ],
                          ),
                          const SizedBox(height: 24),
                          
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton.icon(
                              onPressed: _isBoardingConfirmed ? () {
                                Navigator.pushNamed(context, '/safety-dashboard');
                              } : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryBlue,
                                disabledBackgroundColor: Colors.grey[300],
                                disabledForegroundColor: Colors.grey[600],
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                elevation: 0,
                              ),
                              icon: const Icon(Icons.security),
                              label: Text('Safety', 
                                style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600)),
                            ),
                          )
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
}
