import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../constants.dart';
import '../../services/api_service.dart';
import '../../services/eta_service.dart';
import '../../widgets/ai_agent_fab.dart';

class BusResultsScreen extends StatefulWidget {
  const BusResultsScreen({super.key});

  @override
  State<BusResultsScreen> createState() => _BusResultsScreenState();
}

class _BusResultsScreenState extends State<BusResultsScreen> {
  final ApiService _api = ApiService();

  String? _fromStopId;
  String? _toStopId;
  String _fromStopName = 'From';
  String _toStopName = 'To';
  String? _departureTime;

  List<dynamic> _buses = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_fromStopId == null) {
      final args =
          ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      if (args != null) {
        _fromStopId = args['fromStopId'];
        _toStopId = args['toStopId'];
        _fromStopName = args['fromStopName'] ?? 'From';
        _toStopName = args['toStopName'] ?? 'To';
        _departureTime = args['departureTime'];
        _fetchBuses();
      }
    }
  }

  Future<void> _fetchBuses() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final timeQuery = _departureTime == null
          ? ''
          : '&time=${Uri.encodeQueryComponent(_departureTime!)}';
      final results = await _api
          .get('/api/search/buses?fromStopId=$_fromStopId&toStopId=$_toStopId$timeQuery');
      if (mounted) {
        setState(() {
          _buses = results is List ? results : [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgSurface,
      body: SafeArea(
        child: Column(
          children: [
            // ── Custom header ─────────────────────────────────────────────
            _buildHeader(),

            // ── Route summary pill ────────────────────────────────────────
            _buildRouteSummary(),

            // ── Content ───────────────────────────────────────────────────
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: primaryBlue))
                  : _errorMessage != null
                      ? _buildError()
                      : _buses.isEmpty
                          ? _buildEmpty()
                          : RefreshIndicator(
                              onRefresh: _fetchBuses,
                              color: primaryBlue,
                              child: ListView.builder(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 8, 16, 24),
                                itemCount: _buses.length,
                                itemBuilder: (context, i) =>
                                    _buildBusCard(_buses[i]),
                              ),
                            ),
            ),
          ],
        ),
      ),
      floatingActionButton: const AiAgentFab(),
    );
  }

  // ── Custom header ──────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      color: bgWhite,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: surfaceBlue,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.arrow_back_ios_new_rounded,
                  color: textDark, size: 18),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Available Buses',
                    style: GoogleFonts.poppins(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: textDark,
                    )),
                Text(
                    '${_buses.length} bus${_buses.length != 1 ? 'es' : ''} found',
                    style: GoogleFonts.inter(fontSize: 12, color: textMuted)),
              ],
            ),
          ),
          GestureDetector(
            onTap: _fetchBuses,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: surfaceBlue,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.refresh_rounded,
                  color: primaryBlue, size: 20),
            ),
          ),
        ],
      ),
    );
  }

  // ── Route summary ──────────────────────────────────────────────────────────
  Widget _buildRouteSummary() {
    return Container(
      color: bgWhite,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          gradient: primaryGradient,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('FROM',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withOpacity(0.7),
                      letterSpacing: 1,
                    )),
                Text(_fromStopName,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    )),
              ],
            ),
            const Spacer(),
            const Icon(Icons.arrow_forward_rounded,
                color: Colors.white, size: 20),
            const Spacer(),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('TO',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withOpacity(0.7),
                      letterSpacing: 1,
                    )),
                Text(_toStopName,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    )),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: sosRed.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.error_outline_rounded, size: 36, color: sosRed),
            ),
            const SizedBox(height: 16),
            Text('Could not load buses',
                style: GoogleFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: textDark)),
            const SizedBox(height: 8),
            Text(_errorMessage ?? '',
                style: GoogleFonts.inter(fontSize: 13, color: textMuted),
                textAlign: TextAlign.center),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _fetchBuses,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryBlue,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              icon: const Icon(Icons.refresh_rounded,
                  color: Colors.white, size: 16),
              label: Text('Retry',
                  style: GoogleFonts.inter(
                      color: Colors.white, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: primaryBlue.withOpacity(0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.directions_bus_outlined,
                  size: 48, color: primaryBlue.withOpacity(0.5)),
            ),
            const SizedBox(height: 20),
            Text('No buses found',
                style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: textDark)),
            const SizedBox(height: 8),
            Text(
              'No approved buses run between these stops right now.',
              style: GoogleFonts.inter(fontSize: 14, color: textMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBusCard(Map<String, dynamic> bus) {
    final bool hasActiveTrip = bus['tripSessionId'] != null;
    final bool seatBookingEnabled = bus['seatBookingEnabled'] == true;
    final bool seatDisclaimerRequired = bus['seatDisclaimerRequired'] == true;
    final int? estimatedSeatsLeft = bus['estimatedSeatsLeft'] as int?;
    final String busType = bus['type'] ?? 'NON_AC';
    final bool isAC = busType == 'AC';
    final double fare = (bus['fare'] as num?)?.toDouble() ?? 0.0;

    int etaMins = 0;
    if (hasActiveTrip &&
        bus['currentLat'] != null &&
        bus['currentLng'] != null) {
      final args =
          ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      final double? stopLat = args?['fromStopLat']?.toDouble();
      final double? stopLng = args?['fromStopLng']?.toDouble();
      if (stopLat != null && stopLng != null) {
        etaMins = ETAService.calculateETA(
          bus['currentLat'].toDouble(),
          bus['currentLng'].toDouble(),
          stopLat,
          stopLng,
          bus['currentSpeedKmh']?.toDouble() ?? 30.0,
        );
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: primaryBlue.withOpacity(0.07),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Top row ──────────────────────────────────────────────────
            Row(
              children: [
                // Route number pill
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    gradient: primaryGradient,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(bus['routeNumber']?.toString() ?? '—',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      )),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(bus['plateNumber'] ?? '—',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: textDark,
                          )),
                      Text(bus['routeName'] ?? '',
                          style:
                              GoogleFonts.inter(fontSize: 12, color: textMuted),
                          overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                // Type chip
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isAC
                        ? const Color(0xFFE0F2FE)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(isAC ? '❄️ AC' : 'Non-AC',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: isAC ? const Color(0xFF0369A1) : textMuted,
                        fontWeight: FontWeight.w600,
                      )),
                ),
              ],
            ),

            const SizedBox(height: 12),
            Container(height: 1, color: const Color(0xFFF1F5F9)),
            const SizedBox(height: 12),

            // ── Info row ──────────────────────────────────────────────────
            Row(
              children: [
                // Fare
                _infoChip(
                  label: 'FARE',
                  value: 'LKR ${fare.toStringAsFixed(0)}',
                  valueColor: successGreen,
                ),
                const SizedBox(width: 16),
                if (bus['departureTime'] != null)
                  _infoChip(
                    label: 'DEPARTS',
                    value: bus['departureTime'].toString(),
                    valueColor: textDark,
                  ),
                const Spacer(),
                // Active status chip
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: hasActiveTrip
                        ? successGreen.withOpacity(0.1)
                        : surfaceBlue,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: hasActiveTrip ? successGreen : textLight,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        hasActiveTrip
                            ? etaMins > 0
                                ? 'ARRIVING IN ${etaMins}m'
                                : 'LIVE NOW'
                            : 'SCHEDULED',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: hasActiveTrip ? successGreen : textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // Seat info
            if (seatBookingEnabled && estimatedSeatsLeft != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.event_seat_rounded,
                      size: 14, color: warningAmber),
                  const SizedBox(width: 5),
                  Text('~$estimatedSeatsLeft seats available',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: warningAmber,
                        fontWeight: FontWeight.w600,
                      )),
                  if (seatDisclaimerRequired) ...[
                    const SizedBox(width: 6),
                    Text('(estimate)',
                        style:
                            GoogleFonts.inter(fontSize: 11, color: textMuted)),
                  ],
                ],
              ),
            ],

            const SizedBox(height: 16),

            // ── Action buttons ────────────────────────────────────────────
            Row(
              children: [
                // TRACK
                Expanded(
                  child: ElevatedButton(
                    onPressed: hasActiveTrip
                        ? () {
                            Navigator.pushNamed(context, '/live-tracking',
                                arguments: {
                                  'tripSessionId': bus['tripSessionId'],
                                  'busPlate': bus['plateNumber'],
                                  'routeId': bus['routeId'],
                                  'routeName': bus['routeName'],
                                  'fromStop': {
                                    'id': bus['fromStopId'] ?? _fromStopId,
                                    'name':
                                        bus['fromStopName'] ?? _fromStopName,
                                    'lat': bus['fromStopLat'] ?? 0.0,
                                    'lng': bus['fromStopLng'] ?? 0.0,
                                  },
                                  'toStop': {
                                    'id': bus['toStopId'] ?? _toStopId,
                                    'name': bus['toStopName'] ?? _toStopName,
                                    'lat': bus['toStopLat'] ?? 0.0,
                                    'lng': bus['toStopLng'] ?? 0.0,
                                  },
                                  'fare': fare,
                                  'isBoardingConfirmed': false,
                                });
                          }
                        : null,
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Ink(
                      decoration: BoxDecoration(
                        gradient: hasActiveTrip ? primaryGradient : null,
                        color: hasActiveTrip ? null : surfaceBlue,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.near_me_rounded,
                                size: 16,
                                color:
                                    hasActiveTrip ? Colors.white : textMuted),
                            const SizedBox(width: 8),
                            Text('TRACK',
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color:
                                      hasActiveTrip ? Colors.white : textMuted,
                                )),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // BOOK SEAT
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        seatBookingEnabled ? () => _bookSeat(bus, fare) : null,
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: seatBookingEnabled
                            ? primaryBlue
                            : Colors.grey.shade300,
                      ),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    icon: Icon(Icons.event_seat_rounded,
                        size: 16,
                        color: seatBookingEnabled ? primaryBlue : Colors.grey),
                    label: Text('BOOK SEAT',
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: seatBookingEnabled ? primaryBlue : Colors.grey,
                        )),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _bookSeat(Map<String, dynamic> bus, double fare) {
    final timeSlot = bus['departureTime']?.toString();
    final busId = bus['busId']?.toString();
    final fromStopId = (bus['fromStopId'] ?? _fromStopId)?.toString();
    final toStopId = (bus['toStopId'] ?? _toStopId)?.toString();

    if (busId == null || fromStopId == null || toStopId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Booking details are incomplete.')),
      );
      return;
    }

    if (timeSlot == null || timeSlot.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No booking time slot is available.')),
      );
      return;
    }

    Navigator.pushNamed(context, '/seat-selection', arguments: {
      'busId': busId,
      'busPlate': bus['plateNumber'],
      'plateNumber': bus['plateNumber'],
      'routeNumber': bus['routeNumber'],
      'routeName': bus['routeName'],
      'fromStopId': fromStopId,
      'fromStopName': bus['fromStopName'] ?? _fromStopName,
      'toStopId': toStopId,
      'toStopName': bus['toStopName'] ?? _toStopName,
      'travelDate': DateFormat('yyyy-MM-dd').format(DateTime.now()),
      'timeSlot': timeSlot,
      'fare': fare,
    });
  }

  Widget _infoChip(
      {required String label,
      required String value,
      required Color valueColor}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: textMuted,
              letterSpacing: 0.8,
            )),
        Text(value,
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: valueColor,
            )),
      ],
    );
  }
}
