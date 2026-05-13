import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/backend_client.dart';
import '../../services/background_tracking_service.dart';
import '../../constants.dart';
import '../../widgets/portal_app_bar.dart';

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
  bool _isStartingJourney = false;
  double _currentSpeed = 0.0;
  Duration _duration = Duration.zero;
  String _trackingStatus = 'idle';
  Timer? _timer;
  StreamSubscription<Position>? _webPositionStream;
  IO.Socket? _webSocket;

  @override
  void initState() {
    super.initState();
    _listenToService();
  }

  void _listenToService() {
    if (kIsWeb) return;

    final service = FlutterBackgroundService();

    service.on('locationUpdate').listen((event) {
      if (mounted && _isActive) {
        setState(() {
          _currentSpeed = (event?['speed'] ?? 0.0).toDouble();
        });
      }
    });

    service.on('statusUpdate').listen((event) {
      if (mounted) {
        final status = event?['status'];
        setState(() {
          _trackingStatus = status?.toString() ?? 'idle';
        });
        if (status == 'idle' && _isActive) {
          setState(() => _isActive = false);
        }
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_busInfo == null) {
      final args =
          ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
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
    _webPositionStream?.cancel();
    _webSocket?.disconnect();
    _webSocket?.dispose();
    super.dispose();
  }

  Future<void> _startJourney() async {
    if (_isStartingJourney) return;

    setState(() => _isStartingJourney = true);
    _timer?.cancel();
    _tripSessionId = null;
    _duration = Duration.zero;

    try {
      final locationEnabled = await Geolocator.isLocationServiceEnabled();
      if (!locationEnabled) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please turn on location services.')),
        );
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location permissions are denied')),
          );
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Location permissions are permanently denied')),
        );
        return;
      }

      final response = await _apiService.post('/api/trips/start', {
        'busId': _busInfo!['id'],
        'driverId': _driverId,
      });

      _tripSessionId = response['tripSessionId'];

      await _startTracking();

      setState(() {
        _isActive = true;
        _duration = Duration.zero;
        _trackingStatus = 'starting';
      });
    } catch (e) {
      if (_tripSessionId != null) {
        try {
          await _apiService.post('/api/trips/end', {
            'tripSessionId': _tripSessionId,
          });
        } catch (_) {}
        _tripSessionId = null;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: sosRed));
    } finally {
      if (mounted) {
        setState(() => _isStartingJourney = false);
      }
    }
  }

  Future<void> _startTracking() async {
    if (kIsWeb) {
      await _startWebTracking();
      return;
    }

    await BackgroundTrackingService.initializeService();
    final service = FlutterBackgroundService();

    final isRunning = await service.isRunning();
    if (!isRunning) {
      final started = await service.startService();
      if (!started) {
        throw Exception('Could not start background tracking service');
      }
      await Future.delayed(const Duration(milliseconds: 400));
    }

    service.invoke('startTracking', {
      'tripSessionId': _tripSessionId,
      'busPlate': _busInfo?['plateNumber'] ?? 'Bus',
    });

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        _duration = Duration(seconds: timer.tick);
      });
    });
  }

  Future<void> _startWebTracking() async {
    _webSocket?.disconnect();
    _webSocket?.dispose();
    await _webPositionStream?.cancel();

    _webSocket = IO.io(
      BackendClient.lastSuccessfulBaseUrl ?? SOCKET_URL,
      <String, dynamic>{
        'transports': ['websocket'],
        'autoConnect': false,
        'reconnection': true,
      },
    );

    _webSocket!.onConnect((_) {
      _webSocket!.emit('join-trip', {'tripSessionId': _tripSessionId});
      if (mounted) setState(() => _trackingStatus = 'tracking');
    });

    _webSocket!.onDisconnect((_) {
      if (mounted) setState(() => _trackingStatus = 'disconnected');
    });

    _webSocket!.onConnectError((err) {
      if (mounted) setState(() => _trackingStatus = 'error');
    });

    _webSocket!.connect();

    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10,
    );

    _webPositionStream =
        Geolocator.getPositionStream(locationSettings: locationSettings)
            .listen((position) async {
      final speedKmh = position.speed * 3.6;
      final speed = speedKmh < 0 ? 0.0 : speedKmh;

      final payload = {
        'type': 'location',
        'tripSessionId': _tripSessionId,
        'latitude': position.latitude,
        'longitude': position.longitude,
        'speed': speed,
        'timestamp': DateTime.now().toIso8601String(),
      };

      if (_webSocket?.connected == true) {
        _webSocket!.emit('location', payload);
      } else {
        await _apiService.post('/api/trips/location', payload);
      }

      if (mounted) {
        setState(() {
          _currentSpeed = speed;
        });
      }
    }, onError: (error) {
      if (mounted) setState(() => _trackingStatus = 'location_error');
    });

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _duration = Duration(seconds: timer.tick);
        });
      }
    });
  }

  Future<void> _endJourney() async {
    _timer?.cancel();

    if (kIsWeb) {
      await _webPositionStream?.cancel();
      _webPositionStream = null;
      _webSocket?.emit('end', {'tripSessionId': _tripSessionId});
      _webSocket?.disconnect();
      _webSocket?.dispose();
      _webSocket = null;
    } else {
      final service = FlutterBackgroundService();
      service.invoke('stopTracking');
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
    if (_busInfo == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: bgSurface,
      appBar: PortalAppBar(
        title: "Journey Dashboard",
        onLogout: () async {
          if (_isActive) {
            final confirm = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text("Active Journey"),
                content: const Text(
                    "You are currently in an active journey. Logging out will stop tracking. Continue?"),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text("Cancel")),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text("Logout",
                          style: TextStyle(color: sosRed))),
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
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: primaryGradient,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: primaryBlue.withOpacity(0.2),
                    blurRadius: 15,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Text(_busInfo!['plateNumber'],
                      style: GoogleFonts.poppins(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 1)),
                  Text(_busInfo!['routeName'],
                      style: GoogleFonts.inter(
                          fontSize: 16,
                          color: Colors.white.withOpacity(0.9),
                          fontWeight: FontWeight.w500)),
                  const SizedBox(height: 16),
                  Container(
                    height: 1,
                    color: Colors.white.withOpacity(0.2),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.person_rounded,
                          color: Colors.white70, size: 20),
                      const SizedBox(width: 8),
                      Text(_driverName ?? "Unknown Driver",
                          style: GoogleFonts.inter(
                              fontSize: 15,
                              color: Colors.white,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.circle,
                    size: 12, color: _isActive ? successGreen : textMuted),
                const SizedBox(width: 8),
                Text(
                  _isActive ? "JOURNEY ACTIVE" : "READY TO START",
                  style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: _isActive ? successGreen : textMuted,
                      letterSpacing: 1.2),
                )
              ],
            ),
            if (_isActive || _isStartingJourney) ...[
              const SizedBox(height: 8),
              Text(
                _isStartingJourney
                    ? 'Starting live tracking...'
                    : 'Tracking status: $_trackingStatus',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: textMuted,
                ),
              ),
            ],
            const SizedBox(height: 48),
            if (_isActive) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildStatCard(
                      "Speed", "${_currentSpeed.toStringAsFixed(0)} km/h"),
                  _buildStatCard("Duration", _formatDuration(_duration)),
                ],
              ),
            ],
            const Spacer(),
            if (!_isActive)
              Container(
                height: 60,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [successGreen, Color(0xFF16A34A)]),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                        color: successGreen.withOpacity(0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 6)),
                  ],
                ),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: _isStartingJourney ? null : _startJourney,
                  child: _isStartingJourney
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.4, color: Colors.white),
                        )
                      : Text("START JOURNEY",
                          style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1)),
                ),
              )
            else
              Container(
                height: 60,
                decoration: BoxDecoration(
                  color: sosRed,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                        color: sosRed.withOpacity(0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 6)),
                  ],
                ),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: _endJourney,
                  child: Text("END JOURNEY",
                      style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1)),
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
      width: MediaQuery.of(context).size.width * 0.42,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        children: [
          Text(title,
              style: GoogleFonts.inter(
                  fontSize: 12,
                  color: textMuted,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5)),
          const SizedBox(height: 8),
          Text(value,
              style: GoogleFonts.poppins(
                  fontSize: 22, fontWeight: FontWeight.w800, color: textDark)),
        ],
      ),
    );
  }
}
