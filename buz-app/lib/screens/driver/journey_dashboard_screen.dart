import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../constants.dart';

class JourneyDashboardScreen extends StatefulWidget {
  const JourneyDashboardScreen({super.key});

  @override
  State<JourneyDashboardScreen> createState() => _JourneyDashboardScreenState();
}

class _JourneyDashboardScreenState extends State<JourneyDashboardScreen> {
  final ApiService _apiService = ApiService();
  final AuthService _auth = AuthService();
  
  Map<String, dynamic>? _busInfo;
  String? _driverId;
  String? _driverName;
  String? _tripSessionId;
  
  bool _isActive = false;
  double _currentSpeed = 0.0;
  Duration _duration = Duration.zero;
  Timer? _timer;
  
  IO.Socket? _socket;
  StreamSubscription<Position>? _positionStream;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_busInfo == null) {
      final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      if (args != null) {
        _busInfo = args['busInfo'];
        _driverId = args['driverId'];
        _driverName = args['driverName'];
        // args['busSessionToken'] could be stored in a custom manner if needed, 
        // but ApiService could be modified to accept it explicitly. 
        // Assuming ApiService handles custom headers or the token isn't strictly requested per API spec.
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _positionStream?.cancel();
    _socket?.disconnect();
    super.dispose();
  }

  Future<void> _startJourney() async {
    // 1. Request location permissions
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Location permissions are denied')));
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Location permissions are permanently denied')));
      return;
    }

    // 2. Call API to start trip session
    try {
      final response = await _apiService.post('/api/trips/start', {
        'busId': _busInfo!['id'],
        'driverId': _driverId,
      });
      
      _tripSessionId = response['tripSessionId'];

      setState(() {
        _isActive = true;
      });

      _startTracking();
      
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: sosRed));
    }
  }

  void _startTracking() {
    // 1. Connect to Socket.io
    _socket = IO.io(BASE_URL, <String, dynamic>{
      'transports': ['websocket'],
      'autoConnect': false,
    });
    
    _socket!.connect();
    _socket!.onConnect((_) {
      _socket!.emit('join-trip', {'tripSessionId': _tripSessionId});
    });

    // 2. Start Timer
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        _duration = Duration(seconds: timer.tick);
      });
    });

    // 3. Start Geolocator stream
    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10,
    );

    _positionStream = Geolocator.getPositionStream(locationSettings: locationSettings).listen((Position position) {
      final speedKmh = position.speed * 3.6;
      setState(() {
        _currentSpeed = speedKmh < 0 ? 0 : speedKmh; // Position.speed can be -1 if unavailable
      });

      if (_socket != null && _socket!.connected) {
        _socket!.emit('location', {
          'type': 'location',
          'tripSessionId': _tripSessionId,
          'latitude': position.latitude,
          'longitude': position.longitude,
          'speed': _currentSpeed,
          'timestamp': DateTime.now().toIso8601String(),
        });
      }
    });
  }

  Future<void> _endJourney() async {
    _timer?.cancel();
    _positionStream?.cancel();
    
    if (_socket != null) {
      _socket!.emit('end', {'tripSessionId': _tripSessionId});
      _socket!.disconnect();
    }

    try {
      await _apiService.post('/api/trips/end', {
        'tripSessionId': _tripSessionId,
      });
    } catch (e) {
      // Failed to end on backend, handle appropriately
    }

    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/driver-login');
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    String twoDigitMinutes = twoDigits(duration.inMinutes.remainder(60));
    String twoDigitSeconds = twoDigits(duration.inSeconds.remainder(60));
    return "${twoDigits(duration.inHours)}:$twoDigitMinutes:$twoDigitSeconds";
  }

  @override
  Widget build(BuildContext context) {
    if (_busInfo == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      backgroundColor: bgWhite,
      appBar: AppBar(
        title: const Text("Journey Dashboard"),
        backgroundColor: primaryBlue,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.white),
            onPressed: () async {
              if (_isActive) {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text("Active Journey"),
                    content: const Text("You are currently in an active journey. Logging out will stop tracking. Continue?"),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancel")),
                      TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Logout", style: TextStyle(color: sosRed))),
                    ],
                  ),
                );
                if (confirm != true) return;
                await _endJourney();
              }
              await _auth.logout();
              if (mounted) Navigator.pushReplacementNamed(context, '/login');
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: surfaceBlue,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: primaryBlue.withOpacity(0.3)),
              ),
              child: Column(
                children: [
                  Text(_busInfo!['plateNumber'], style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: primaryBlue)),
                  Text(_busInfo!['routeName'], style: const TextStyle(fontSize: 16, color: textDark)),
                  const SizedBox(height: 8),
                  const Divider(),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.person, color: textMuted, size: 20),
                      const SizedBox(width: 8),
                      Text(_driverName ?? "Unknown Driver", style: const TextStyle(fontSize: 16, color: textDark, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.circle, size: 16, color: _isActive ? successGreen : Colors.grey),
                const SizedBox(width: 8),
                Text(
                  _isActive ? "Journey Active" : "Ready to Start",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _isActive ? successGreen : Colors.grey),
                )
              ],
            ),
            const SizedBox(height: 48),
            if (_isActive) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildStatCard("Speed", "${_currentSpeed.toStringAsFixed(0)} km/h"),
                  _buildStatCard("Duration", _formatDuration(_duration)),
                ],
              ),
            ],
            const Spacer(),
            if (!_isActive)
              SizedBox(
                height: 60,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: successGreen,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _startJourney,
                  child: const Text("START JOURNEY", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                ),
              )
            else
              SizedBox(
                height: 60,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: sosRed,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _endJourney,
                  child: const Text("END JOURNEY", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                ),
              ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(String title, String value) {
    return Container(
      width: 140,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, spreadRadius: 1),
        ],
      ),
      child: Column(
        children: [
          Text(title, style: const TextStyle(fontSize: 14, color: textMuted)),
          const SizedBox(height: 8),
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: textDark)),
        ],
      ),
    );
  }
}
