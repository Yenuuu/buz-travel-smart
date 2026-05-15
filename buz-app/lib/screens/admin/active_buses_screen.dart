// Purpose: Builds the Active Buses screen for the admin area of the Flutter app.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../constants.dart';
import '../../services/api_service.dart';
import '../../widgets/portal_app_bar.dart';

class ActiveBusesScreen extends StatefulWidget {
  const ActiveBusesScreen({super.key});

  @override
  State<ActiveBusesScreen> createState() => _ActiveBusesScreenState();
}

class _ActiveBusesScreenState extends State<ActiveBusesScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _api = ApiService();
  List<dynamic> _activeTrips = [];
  bool _isLoading = true;
  Timer? _timer;

  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1000))
      ..repeat(reverse: true);
    _fetchActiveTrips();
    _timer =
        Timer.periodic(const Duration(seconds: 30), (_) => _fetchActiveTrips());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _fetchActiveTrips() async {
    try {
      final res = await _api.get('/api/trips/active');
      if (mounted)
        setState(() {
          _activeTrips = res;
          _isLoading = false;
        });
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: surfaceBlue,
      appBar: PortalAppBar(
        title: 'Active Buses',
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Row(
              children: [
                ScaleTransition(
                  scale: _pulseController.drive(Tween(begin: 0.8, end: 1.2)),
                  child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                          color: Colors.white, shape: BoxShape.circle)),
                ),
                const SizedBox(width: 6),
                Text('LIVE',
                    style: GoogleFonts.inter(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: Colors.white)),
              ],
            ),
          )
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _activeTrips.isEmpty
              ? _buildEmptyState()
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _activeTrips.length,
                  itemBuilder: (ctx, i) => _buildTripCard(_activeTrips[i]),
                ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.directions_bus_outlined,
              size: 64, color: textMuted.withOpacity(0.5)),
          const SizedBox(height: 16),
          Text('No buses currently active',
              style: GoogleFonts.inter(
                  color: textMuted, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildTripCard(dynamic trip) {
    final speed = (trip['currentSpeedKmh'] as num?)?.toDouble() ?? 0.0;
    final isMoving = speed > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: bgWhite,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10)
          ]),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: primaryBlue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.location_on, color: primaryBlue)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(trip['bus']?['plateNumber'] ?? 'Unknown',
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold, fontSize: 16)),
                Text(trip['bus']?['route']?['name'] ?? 'Route Unknown',
                    style: GoogleFonts.inter(color: textMuted, fontSize: 13)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.person, size: 14, color: textMuted),
                    const SizedBox(width: 4),
                    Text(trip['driver']?['name'] ?? 'Driver Unknown',
                        style: GoogleFonts.inter(fontSize: 13)),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${speed.toStringAsFixed(1)} km/h',
                  style: GoogleFonts.inter(
                      fontWeight: FontWeight.bold,
                      color: isMoving ? successGreen : textMuted,
                      fontSize: 14)),
              const SizedBox(height: 4),
              FadeTransition(
                  opacity: _pulseController,
                  child: Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                          color: primaryBlue, shape: BoxShape.circle))),
            ],
          ),
        ],
      ),
    );
  }
}
