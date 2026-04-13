import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../constants.dart';
import '../../services/api_service.dart';
import '../../services/eta_service.dart';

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

  List<dynamic> _buses = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_fromStopId == null) {
      final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      if (args != null) {
        _fromStopId = args['fromStopId'];
        _toStopId = args['toStopId'];
        _fromStopName = args['fromStopName'] ?? 'From';
        _toStopName = args['toStopName'] ?? 'To';
        _fetchBuses();
      }
    }
  }

  Future<void> _fetchBuses() async {
    setState(() { _isLoading = true; _errorMessage = null; });
    try {
      final results = await _api.get('/api/search/buses?fromStopId=$_fromStopId&toStopId=$_toStopId');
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
      backgroundColor: surfaceBlue,
      appBar: AppBar(
        backgroundColor: primaryBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          '$_fromStopName → $_toStopName',
          style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _fetchBuses,
          )
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: primaryBlue))
          : _errorMessage != null
              ? _buildError()
              : _buses.isEmpty
                  ? _buildEmpty()
                  : RefreshIndicator(
                      onRefresh: _fetchBuses,
                      color: primaryBlue,
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        itemCount: _buses.length,
                        itemBuilder: (context, index) => _buildBusCard(_buses[index]),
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
            Icon(Icons.error_outline, size: 56, color: sosRed.withOpacity(0.7)),
            const SizedBox(height: 16),
            Text('Could not load buses', style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w600, color: textDark)),
            const SizedBox(height: 8),
            Text(_errorMessage ?? '', style: GoogleFonts.inter(fontSize: 13, color: textMuted), textAlign: TextAlign.center),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _fetchBuses,
              style: ElevatedButton.styleFrom(backgroundColor: primaryBlue, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              child: Text('Retry', style: GoogleFonts.inter(color: Colors.white)),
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
            Icon(Icons.directions_bus_outlined, size: 64, color: textMuted.withOpacity(0.5)),
            const SizedBox(height: 16),
            Text('No buses found', style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w600, color: textDark)),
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

    // Calculate ETA if active trip
    int etaMins = 0;
    if (hasActiveTrip && bus['currentLat'] != null && bus['currentLng'] != null) {
      // Dummy fromStop lat/lng — in a real integration would come from the search query args
      // We'll show ETA based on the fromStop passed in via arguments
      final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      final double? stopLat = args?['fromStopLat']?.toDouble();
      final double? stopLng = args?['fromStopLng']?.toDouble();
      if (stopLat != null && stopLng != null) {
        etaMins = ETAService.calculateETA(
          bus['currentLat'].toDouble(),
          bus['currentLng'].toDouble(),
          stopLat, stopLng,
          bus['currentSpeedKmh']?.toDouble() ?? 30.0,
        );
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(16),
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
            // ── Top row: Route badge + plate + type chip ───────────────
            Row(
              children: [
                // Route number pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: primaryBlue,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(bus['routeNumber']?.toString() ?? '—',
                    style: GoogleFonts.inter(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    )),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(bus['plateNumber'] ?? '—',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: textDark,
                    )),
                ),
                // AC / Non-AC chip
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isAC ? const Color(0xFFE0F2FE) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(isAC ? '❄️ AC' : 'Non-AC',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: isAC ? const Color(0xFF0369A1) : textMuted,
                      fontWeight: FontWeight.w500,
                    )),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Route name
            Text(bus['routeName'] ?? '',
              style: GoogleFonts.inter(fontSize: 13, color: textMuted)),
            const SizedBox(height: 10),

            // ── Info row ───────────────────────────────────────────────
            Row(
              children: [
                // Departure time
                if (bus['departureTime'] != null) ...[
                  const Icon(Icons.schedule, size: 15, color: textMuted),
                  const SizedBox(width: 4),
                  Text(bus['departureTime'].toString(),
                    style: GoogleFonts.inter(fontSize: 13, color: textMuted)),
                  const SizedBox(width: 14),
                ],
                // Fare
                const Icon(Icons.attach_money, size: 15, color: successGreen),
                Text('LKR ${fare.toStringAsFixed(0)}',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: successGreen,
                  )),
              ],
            ),

            // ── ETA (active trip only) ─────────────────────────────────
            if (hasActiveTrip) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.access_time, size: 15, color: primaryBlue),
                  const SizedBox(width: 4),
                  Text(etaMins > 0 ? 'Bus arrives ~$etaMins mins' : 'Bus is active',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: primaryBlue,
                      fontWeight: FontWeight.w500,
                    )),
                ],
              ),
            ],

            // ── Seat info ──────────────────────────────────────────────
            if (seatBookingEnabled && estimatedSeatsLeft != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.event_seat, size: 15, color: Color(0xFFD97706)),
                  const SizedBox(width: 4),
                  Text('~$estimatedSeatsLeft seats available',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: const Color(0xFFD97706),
                      fontWeight: FontWeight.w500,
                    )),
                ],
              ),
              if (seatDisclaimerRequired) ...[
                const SizedBox(height: 4),
                Text('Seat count is estimated. Availability not guaranteed.',
                  style: GoogleFonts.inter(fontSize: 11, color: textMuted)),
              ],
            ],

            const SizedBox(height: 16),

            // ── Action buttons ─────────────────────────────────────────
            Row(
              children: [
                // TRACK button
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: hasActiveTrip ? () {
                      Navigator.pushNamed(context, '/live-tracking', arguments: {
                        'tripSessionId': bus['tripSessionId'],
                        'busPlate': bus['plateNumber'],
                        'routeName': bus['routeName'],
                        'fromStop': {
                          'name': _fromStopName,
                          'lat': (ModalRoute.of(context)?.settings.arguments as Map?)
                              ?['fromStopLat'] ?? 0.0,
                          'lng': (ModalRoute.of(context)?.settings.arguments as Map?)
                              ?['fromStopLng'] ?? 0.0,
                        },
                        'toStop': {
                          'name': _toStopName,
                          'lat': (ModalRoute.of(context)?.settings.arguments as Map?)
                              ?['toStopLat'] ?? 0.0,
                          'lng': (ModalRoute.of(context)?.settings.arguments as Map?)
                              ?['toStopLng'] ?? 0.0,
                        },
                        'fare': fare,
                        'isBoardingConfirmed': false,
                      });
                    } : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryBlue,
                      disabledBackgroundColor: Colors.grey.shade200,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    icon: const Icon(Icons.location_on, size: 16, color: Colors.white),
                    label: Text('TRACK',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: hasActiveTrip ? Colors.white : Colors.grey,
                      )),
                  ),
                ),
                const SizedBox(width: 10),
                // BOOK SEAT button
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: seatBookingEnabled ? () {
                      Navigator.pushNamed(context, '/seat-booking', arguments: {
                        'busId': bus['busId'],
                        'busPlate': bus['plateNumber'],
                        'routeName': bus['routeName'],
                        'fromStopId': _fromStopId,
                        'toStopId': _toStopId,
                        'fare': fare,
                      });
                    } : null,
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: seatBookingEnabled ? primaryBlue : Colors.grey.shade300,
                      ),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    icon: Icon(Icons.event_seat, size: 16,
                      color: seatBookingEnabled ? primaryBlue : Colors.grey),
                    label: Text('BOOK SEAT',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600,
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
}
