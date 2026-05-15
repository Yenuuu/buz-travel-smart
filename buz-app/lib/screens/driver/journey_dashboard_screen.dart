// Purpose: Builds the Journey Dashboard screen for the driver area of the Flutter app.
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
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
  String? _busSessionToken;
  String? _tripSessionId;

  bool _isActive = false;
  bool _isStartingJourney = false;
  bool _isLoadingBookings = false;
  String? _bookingError;
  final TextEditingController _bookingSearchController =
      TextEditingController();
  List<dynamic> _bookings = [];
  List<String> _seatLayout = [];
  List<List<String>> _seatLayoutRows = [];
  final Set<String> _checkingInBookingIds = {};
  double _currentSpeed = 0.0;
  Duration _duration = Duration.zero;
  String _trackingStatus = 'idle';
  Timer? _timer;
  StreamSubscription<Position>? _webPositionStream;
  io.Socket? _webSocket;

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
        _busSessionToken = args['busSessionToken'];
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _webPositionStream?.cancel();
    _webSocket?.disconnect();
    _webSocket?.dispose();
    _bookingSearchController.dispose();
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
      await _loadBookings();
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

    _webSocket = io.io(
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
        Geolocator.getPositionStream(locationSettings: locationSettings).listen(
            (position) async {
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
    setState(() {
      _bookings = [];
      _seatLayout = [];
      _seatLayoutRows = [];
      _bookingError = null;
    });
    Navigator.pushReplacementNamed(context, '/driver-login');
  }

  Map<String, String> get _driverHeaders => {
        if (_busSessionToken != null) 'x-bus-session-token': _busSessionToken!,
        if (_driverId != null) 'x-driver-id': _driverId!,
      };

  Future<void> _loadBookings() async {
    if (_tripSessionId == null) return;

    setState(() {
      _isLoadingBookings = true;
      _bookingError = null;
    });

    try {
      final response = await _apiService.get(
        '/api/driver/trips/$_tripSessionId/bookings',
        extraHeaders: _driverHeaders,
      );
      if (!mounted) return;
      setState(() {
        _bookings = response['bookings'] is List ? response['bookings'] : [];
        _seatLayout = (response['seatLayout'] as List? ?? [])
            .map((seat) => seat.toString())
            .toList();
        _seatLayoutRows = _normalizeSeatLayoutRows(
          response['seatLayoutRows'],
          fallbackSeats: _seatLayout,
        );
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _bookingError = e.toString());
    } finally {
      if (mounted) setState(() => _isLoadingBookings = false);
    }
  }

  Future<void> _checkInBooking(dynamic booking) async {
    final bookingId = booking['id']?.toString();
    if (bookingId == null || _tripSessionId == null) return;
    if (booking['checkInStatus'] == 'CHECKED_IN') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Passenger is already checked in')),
      );
      return;
    }

    setState(() => _checkingInBookingIds.add(bookingId));
    try {
      final response = await _apiService.patch(
        '/api/driver/bookings/$bookingId/check-in',
        {'tripId': _tripSessionId, 'driverId': _driverId},
        extraHeaders: _driverHeaders,
      );
      final updated = response['booking'];
      if (!mounted) return;
      setState(() {
        final index = _bookings.indexWhere((item) => item['id'] == bookingId);
        if (index >= 0) _bookings[index] = updated;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Seat ${booking['seatNumber']} checked in'),
          backgroundColor: successGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: sosRed),
      );
    } finally {
      if (mounted) setState(() => _checkingInBookingIds.remove(bookingId));
    }
  }

  List<dynamic> get _filteredBookings {
    final query = _bookingSearchController.text.trim().toLowerCase();
    if (query.isEmpty) return _bookings;
    return _bookings.where((booking) {
      final values = [
        booking['seatNumber'],
        booking['passengerName'],
        booking['passengerPhone'],
        booking['bookingCode'],
      ].map((value) => value?.toString().toLowerCase() ?? '');
      return values.any((value) => value.contains(query));
    }).toList();
  }

  List<List<String>> _normalizeSeatLayoutRows(
    dynamic rawRows, {
    required List<String> fallbackSeats,
  }) {
    if (rawRows is List) {
      final rows = rawRows
          .whereType<List>()
          .map((row) => row.map((seat) => seat?.toString() ?? '').toList())
          .where((row) => row.any((seat) => seat.trim().isNotEmpty))
          .toList();
      if (rows.isNotEmpty) return rows;
    }

    const fallbackColumns = 4;
    final rows = <List<String>>[];
    for (var index = 0;
        index < fallbackSeats.length;
        index += fallbackColumns) {
      rows.add(
        fallbackSeats
            .skip(index)
            .take(fallbackColumns)
            .map((seat) => seat.toString())
            .toList(),
      );
    }
    return rows;
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    String twoDigitMinutes = twoDigits(duration.inMinutes.remainder(60));
    String twoDigitSeconds = twoDigits(duration.inSeconds.remainder(60));
    return "${twoDigits(duration.inHours)}:$twoDigitMinutes:$twoDigitSeconds";
  }

  Widget _buildJourneyOverview() {
    return ListView(
      padding: const EdgeInsets.only(top: 16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildStatCard("Speed", "${_currentSpeed.toStringAsFixed(0)} km/h"),
            _buildStatCard("Duration", _formatDuration(_duration)),
          ],
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: bgWhite,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Icon(Icons.route_outlined, color: primaryBlue),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _trackingStatus == 'tracking'
                      ? 'Live tracking is active'
                      : 'Tracking status: $_trackingStatus',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    color: textDark,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBookingsPanel() {
    if (!_isActive || _tripSessionId == null) {
      return _buildEmptyBookingsState(
          'Start a journey to view passenger bookings.');
    }

    if (_isLoadingBookings) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_bookingError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cloud_off_outlined, color: sosRed, size: 42),
              const SizedBox(height: 12),
              Text(
                'Could not load bookings',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _bookingError!,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(color: textMuted, fontSize: 12),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _loadBookings,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final filtered = _filteredBookings;
    return RefreshIndicator(
      onRefresh: _loadBookings,
      child: ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        children: [
          _buildSeatGrid(),
          const SizedBox(height: 12),
          TextField(
            controller: _bookingSearchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search seat, passenger, phone or code',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'Refresh bookings',
                icon: const Icon(Icons.refresh),
                onPressed: _loadBookings,
              ),
              filled: true,
              fillColor: bgWhite,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_bookings.isEmpty)
            _buildEmptyBookingsState('No bookings for this journey yet.')
          else if (filtered.isEmpty)
            _buildEmptyBookingsState('No matching bookings found.')
          else
            ...filtered.map(_buildBookingCard),
        ],
      ),
    );
  }

  Widget _buildSeatGrid() {
    if (_seatLayoutRows.isEmpty && _seatLayout.isEmpty) {
      return const SizedBox.shrink();
    }

    final bookingsBySeat = {
      for (final booking in _bookings)
        booking['seatNumber']?.toString(): booking,
    };
    final rows = _seatLayoutRows.isNotEmpty
        ? _seatLayoutRows
        : _normalizeSeatLayoutRows(null, fallbackSeats: _seatLayout);
    final columnCount = rows.fold<int>(
      0,
      (max, row) => row.length > max ? row.length : max,
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Seat Map',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const gap = 8.0;
                  final availableWidth =
                      constraints.maxWidth - ((columnCount - 1) * gap);
                  final seatWidth = (availableWidth / columnCount)
                      .clamp(44.0, 76.0)
                      .toDouble();
                  final seatHeight =
                      (seatWidth * 0.72).clamp(36.0, 54.0).toDouble();

                  return Column(
                    children: rows.map((row) {
                      return Padding(
                        padding: EdgeInsets.only(
                          bottom: row == rows.last ? 0 : gap,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(columnCount, (index) {
                            final seat = index < row.length ? row[index] : '';
                            final normalizedSeat = seat.trim();
                            final isSpacer = normalizedSeat.isEmpty;
                            final booking = bookingsBySeat[normalizedSeat];
                            final checkedIn =
                                booking?['checkInStatus'] == 'CHECKED_IN';
                            final booked = booking != null;
                            final color = checkedIn
                                ? successGreen
                                : booked
                                    ? primaryBlue
                                    : surfaceBlue;
                            final textColor =
                                booked || checkedIn ? Colors.white : textMuted;

                            return Padding(
                              padding: EdgeInsets.only(
                                right: index == columnCount - 1 ? 0 : gap,
                              ),
                              child: SizedBox(
                                width: seatWidth,
                                height: seatHeight,
                                child: isSpacer
                                    ? const SizedBox.shrink()
                                    : Container(
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: color,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          normalizedSeat,
                                          style: GoogleFonts.inter(
                                            color: textColor,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                              ),
                            );
                          }),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookingCard(dynamic booking) {
    final checkedIn = booking['checkInStatus'] == 'CHECKED_IN';
    final bookingId = booking['id']?.toString() ?? '';
    final checkingIn = _checkingInBookingIds.contains(bookingId);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: checkedIn
              ? successGreen.withValues(alpha: 0.35)
              : Colors.transparent,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: checkedIn ? successGreen : primaryBlue,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  booking['seatNumber']?.toString() ?? '-',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      booking['passengerName'] ?? 'Unknown Passenger',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w700,
                        color: textDark,
                      ),
                    ),
                    Text(
                      booking['passengerPhone']?.toString().isNotEmpty == true
                          ? booking['passengerPhone']
                          : 'No phone number',
                      style: GoogleFonts.inter(fontSize: 12, color: textMuted),
                    ),
                  ],
                ),
              ),
              _buildStatusChip(checkedIn ? 'CHECKED IN' : 'PENDING'),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${booking['pickupLocation'] ?? 'Pickup not set'} -> ${booking['dropoffLocation'] ?? 'Drop-off not set'}',
            style: GoogleFonts.inter(fontSize: 13, color: textDark),
          ),
          const SizedBox(height: 6),
          Text(
            'Booking ${booking['bookingCode'] ?? bookingId} | ${booking['bookingStatus'] ?? 'CONFIRMED'}',
            style: GoogleFonts.inter(fontSize: 12, color: textMuted),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: checkedIn || checkingIn
                  ? null
                  : () => _checkInBooking(booking),
              icon: checkingIn
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(checkedIn ? Icons.check_circle : Icons.how_to_reg),
              label: Text(checkedIn ? 'Checked In' : 'Check In'),
              style: FilledButton.styleFrom(
                backgroundColor: checkedIn ? successGreen : primaryBlue,
                disabledBackgroundColor: checkedIn ? successGreen : textLight,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusChip(String label) {
    final checkedIn = label == 'CHECKED IN';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color:
            (checkedIn ? successGreen : warningAmber).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 10,
          color: checkedIn ? successGreen : warningAmber,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildEmptyBookingsState(String message) {
    return Container(
      constraints: const BoxConstraints(minHeight: 180),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.event_seat_outlined, size: 42, color: textLight),
          const SizedBox(height: 12),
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
          final navigator = Navigator.of(context);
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
          if (mounted) navigator.pushReplacementNamed('/login');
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
                    color: primaryBlue.withValues(alpha: 0.2),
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
                          color: Colors.white.withValues(alpha: 0.9),
                          fontWeight: FontWeight.w500)),
                  const SizedBox(height: 16),
                  Container(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.2),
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
            const SizedBox(height: 20),
            if (_isActive)
              Expanded(
                child: DefaultTabController(
                  length: 2,
                  child: Column(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: bgWhite,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: TabBar(
                          labelColor: primaryBlue,
                          unselectedLabelColor: textMuted,
                          indicatorColor: primaryBlue,
                          tabs: const [
                            Tab(
                              icon: Icon(Icons.speed),
                              text: 'Journey',
                            ),
                            Tab(
                              icon: Icon(Icons.event_seat_outlined),
                              text: 'Bookings',
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _buildJourneyOverview(),
                            _buildBookingsPanel(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Expanded(
                child: _buildEmptyBookingsState(
                  'Start a journey to view passenger bookings.',
                ),
              ),
            const SizedBox(height: 16),
            if (!_isActive)
              Container(
                height: 60,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [successGreen, Color(0xFF16A34A)]),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                        color: successGreen.withValues(alpha: 0.3),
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
                        color: sosRed.withValues(alpha: 0.3),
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
              color: Colors.black.withValues(alpha: 0.03),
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
