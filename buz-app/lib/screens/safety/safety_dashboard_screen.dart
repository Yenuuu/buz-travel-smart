// Purpose: Builds the Safety Dashboard screen for the safety area of the Flutter app.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../constants.dart';
import '../../services/active_boarding_service.dart';
import '../../services/api_service.dart';
import '../../services/geofencing_service.dart';

class SafetyDashboardScreen extends StatefulWidget {
  const SafetyDashboardScreen({super.key});

  @override
  State<SafetyDashboardScreen> createState() => _SafetyDashboardScreenState();
}

class _SafetyDashboardScreenState extends State<SafetyDashboardScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _api = ApiService();
  final GeofencingService _geofencing = GeofencingService();
  final ActiveBoardingService _activeBoarding = ActiveBoardingService();

  String? _boardingSessionId;
  String? _tripSessionId;
  String? _busPlate;
  String? _routeName;
  String? _toStopName;
  double _fareCharged = 0;

  bool _hasAlighted = false;
  bool _showSosOverlay = false;
  bool _hasLoadedJourneyArgs = false;
  bool _destinationPromptOpen = false;

  late AnimationController _sosAnimController;
  late Animation<double> _sosScaleAnimation;

  @override
  void initState() {
    super.initState();
    _sosAnimController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 300));
    _sosScaleAnimation =
        CurvedAnimation(parent: _sosAnimController, curve: Curves.easeOutBack);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasLoadedJourneyArgs) return;
    _hasLoadedJourneyArgs = true;

    final args =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    if (args != null) {
      _applyJourneyArgs(args);
      unawaited(_activeBoarding.save(args));
    } else {
      unawaited(_restoreActiveJourney());
    }
  }

  Future<void> _restoreActiveJourney() async {
    final active = await _activeBoarding.read();
    if (!mounted || active == null || _boardingSessionId != null) return;
    setState(() => _applyJourneyArgs(active, startVerification: false));
    _startOnboardVerification();
  }

  void _applyJourneyArgs(Map<String, dynamic> args,
      {bool startVerification = true}) {
    _boardingSessionId = args['boardingSessionId']?.toString();
    _tripSessionId = args['tripSessionId']?.toString();
    _busPlate = args['busPlate']?.toString();
    _routeName = args['routeName']?.toString();
    _toStopName = args['toStopName']?.toString() ?? 'Destination';
    _fareCharged = (args['fare'] as num?)?.toDouble() ?? 0;

    if (startVerification) {
      _startOnboardVerification();
    }
  }

  void _startOnboardVerification() {
    if (_boardingSessionId == null) return;
    _geofencing.startOnboardVerification(
      boardingSessionId: _boardingSessionId!,
      onAlightDetected: () {
        if (mounted && !_hasAlighted) {
          setState(() => _hasAlighted = true);
        }
      },
      onDestinationNearby: _handleDestinationNearby,
    );
  }

  Future<void> _handleDestinationNearby(Map<String, dynamic> data) async {
    if (!mounted || _destinationPromptOpen || _hasAlighted) return;

    _destinationPromptOpen = true;
    final distance = data['destinationDistanceMetres'];
    final subtitle = distance == null
        ? 'You are close to $_toStopName.'
        : 'You are about ${distance}m from $_toStopName.';

    final shouldEnd = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reached your destination?',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Text(subtitle, style: GoogleFonts.inter(color: textDark)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Not yet', style: GoogleFonts.inter(color: textMuted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: primaryBlue),
            child: Text('End Journey',
                style: GoogleFonts.inter(color: Colors.white)),
          ),
        ],
      ),
    );

    _destinationPromptOpen = false;
    if (shouldEnd == true) {
      await _endJourney();
    }
  }

  @override
  void dispose() {
    _geofencing.stopVerification();
    _sosAnimController.dispose();
    super.dispose();
  }

  Future<void> _triggerSos() async {
    final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text('Send Emergency Alert?',
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold, color: sosRed)),
              content: Text(
                  'This will log your location immediately and alert authorities.',
                  style: GoogleFonts.inter(color: textDark)),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text('Cancel',
                      style: GoogleFonts.inter(color: textMuted)),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(backgroundColor: sosRed),
                  child: Text('Confirm SOS',
                      style: GoogleFonts.inter(
                          color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
            ));

    if (confirm != true || _boardingSessionId == null) return;

    try {
      final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.best);
      await _api.post('/api/safety/sos', {
        'boardingSessionId': _boardingSessionId,
        'latitude': pos.latitude,
        'longitude': pos.longitude,
      });

      // Show full-screen red overlay animation
      setState(() => _showSosOverlay = true);
      _sosAnimController.forward();

      await Future.delayed(const Duration(seconds: 3));

      if (mounted) {
        _sosAnimController.reverse();
        setState(() => _showSosOverlay = false);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to send SOS: $e')));
      }
    }
  }

  Future<void> _endJourney() async {
    // Stop geofencing
    _geofencing.stopVerification();

    try {
      if (_boardingSessionId != null) {
        final result = await _api.post('/api/trips/end-boarding', {
          'boardingSessionId': _boardingSessionId,
          'fareCharged': _fareCharged,
        });
        await _activeBoarding.clear();
        final historyId =
            result is Map<String, dynamic> ? result['journeyHistoryId'] : null;
        if (mounted && historyId != null) {
          Navigator.pushReplacementNamed(context, '/post-journey-rating',
              arguments: {
                'historyId': historyId,
              });
        } else if (mounted) {
          Navigator.pushReplacementNamed(context, '/passenger-home');
        }
      } else {
        await _activeBoarding.clear();
        Navigator.pushReplacementNamed(context, '/passenger-home');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not end journey: $e')),
        );
      }
    }
  }

  Future<void> _confirmEndJourney() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('End journey?',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Text('This will complete your current bus journey.',
            style: GoogleFonts.inter(color: textDark)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: GoogleFonts.inter(color: textMuted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: successGreen),
            child: Text('End Journey',
                style: GoogleFonts.inter(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _endJourney();
    }
  }

  void _shareLocation() {
    if (_tripSessionId == null) return;
    Share.share(
        "I'm on Bus $_busPlate on Route $_routeName. Track live: buz://track/$_tripSessionId");
  }

  Future<void> _showDriverInfo() async {
    if (_tripSessionId == null) return;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => FutureBuilder<dynamic>(
        future: _api.get('/api/safety/driver-info/$_tripSessionId'),
        builder: (ctx, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox(
                height: 200, child: Center(child: CircularProgressIndicator()));
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Container(
              height: 200,
              alignment: Alignment.center,
              child: Text('Could not load driver info',
                  style: GoogleFonts.inter(color: textMuted)),
            );
          }

          final data = snapshot.data as Map<String, dynamic>;
          final String name = data['driverName'] ?? 'Unknown';

          return Container(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(10))),
                const SizedBox(height: 24),
                CircleAvatar(
                  radius: 40,
                  backgroundColor: primaryBlue.withOpacity(0.1),
                  backgroundImage: data['driverPhoto'] != null &&
                          data['driverPhoto'].toString().startsWith('http')
                      ? NetworkImage(data['driverPhoto'])
                      : null,
                  child: data['driverPhoto'] == null
                      ? Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
                          style: GoogleFonts.poppins(
                              fontSize: 28,
                              color: primaryBlue,
                              fontWeight: FontWeight.bold))
                      : null,
                ),
                const SizedBox(height: 16),
                Text(name,
                    style: GoogleFonts.poppins(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: textDark)),
                const SizedBox(height: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                      color: surfaceBlue,
                      borderRadius: BorderRadius.circular(8)),
                  child: Text('NIC: ${data['maskedNic'] ?? '****'}',
                      style: GoogleFonts.inter(
                          fontSize: 14,
                          color: textMuted,
                          fontWeight: FontWeight.w500)),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.directions_bus, size: 16, color: textMuted),
                    const SizedBox(width: 6),
                    Text('Bus Plate: ${data['busPlate'] ?? _busPlate}',
                        style:
                            GoogleFonts.inter(fontSize: 14, color: textDark)),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showReportComplaint() {
    final complaintCtrl = TextEditingController();
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 24,
            right: 24,
            top: 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Report an Issue',
                  style: GoogleFonts.poppins(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: textDark)),
              const SizedBox(height: 8),
              Text(
                  'Describe the problem (driving, cleanliness, safety concern):',
                  style: GoogleFonts.inter(fontSize: 14, color: textMuted)),
              const SizedBox(height: 16),
              TextField(
                controller: complaintCtrl,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: 'Enter your complaint...',
                  hintStyle: GoogleFonts.inter(color: Colors.grey.shade400),
                  filled: true,
                  fillColor: surfaceBlue,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          if (complaintCtrl.text.trim().isEmpty) return;
                          setS(() => isSubmitting = true);
                          try {
                            await _api.post('/api/safety/complaint', {
                              'boardingSessionId': _boardingSessionId,
                              'description': complaintCtrl.text.trim(),
                            });
                            if (mounted) {
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text(
                                          'Complaint submitted successfully.')));
                            }
                          } catch (e) {
                            setS(() => isSubmitting = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Failed: $e')));
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEA580C), // Orange
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : Text('Submit Report',
                          style: GoogleFonts.inter(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.white)),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  void _callHelpline() async {
    final Uri url = Uri.parse('tel:1938');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: surfaceBlue,
      appBar: AppBar(
        title: Text('Safety Dashboard',
            style: GoogleFonts.poppins(
                color: Colors.white, fontWeight: FontWeight.w600)),
        backgroundColor: primaryBlue,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: Stack(
        children: [
          Column(
            children: [
              // Journey Status Bar
              Container(
                width: double.infinity,
                color: bgWhite,
                padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                          color: successGreen, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Active — Route ${_routeName ?? '...'} → ${_toStopName ?? '...'}',
                        style: GoogleFonts.inter(
                            fontWeight: FontWeight.w600,
                            color: textDark,
                            fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),

              // Alighting Banner
              if (_hasAlighted)
                Container(
                  width: double.infinity,
                  color: const Color(0xFFFEF3C7), // Amber 100
                  padding:
                      const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.info_outline,
                              color: Color(0xFFD97706)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                                'It looks like you may have alighted. End journey?',
                                style: GoogleFonts.inter(
                                    color: const Color(0xFF92400E),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          ElevatedButton(
                            onPressed: _endJourney,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFD97706),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8)),
                            ),
                            child: Text('Yes, End Journey',
                                style: GoogleFonts.inter(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13)),
                          ),
                          const SizedBox(width: 12),
                          TextButton(
                            onPressed: () =>
                                setState(() => _hasAlighted = false),
                            child: Text('No, Still On Bus',
                                style: GoogleFonts.inter(
                                    color: const Color(0xFF92400E),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13)),
                          ),
                        ],
                      )
                    ],
                  ),
                ),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      // BIG RED SOS BUTTON
                      const SizedBox(height: 20),
                      GestureDetector(
                        onTap: _triggerSos,
                        child: Container(
                          width: 140,
                          height: 140,
                          decoration: BoxDecoration(
                            color: sosRed,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                  color: sosRed.withOpacity(0.4),
                                  blurRadius: 24,
                                  spreadRadius: 8),
                            ],
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.campaign,
                                  color: Colors.white, size: 40),
                              const SizedBox(height: 4),
                              Text('SOS',
                                  style: GoogleFonts.poppins(
                                      color: Colors.white,
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 2)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 40),

                      // 3 Action Cards
                      _buildActionCard(
                        title: 'Share Bus Location',
                        icon: Icons.share,
                        iconColor: primaryBlue,
                        onTap: _shareLocation,
                      ),
                      _buildActionCard(
                        title: 'Driver Information',
                        icon: Icons.person,
                        iconColor: primaryBlue,
                        onTap: _showDriverInfo,
                      ),
                      _buildActionCard(
                        title: 'Report / Complaint',
                        icon: Icons.flag,
                        iconColor: const Color(0xFFEA580C), // Orange
                        onTap: _showReportComplaint,
                      ),
                      _buildActionCard(
                        title: 'End Journey',
                        icon: Icons.check_circle_outline,
                        iconColor: successGreen,
                        onTap: _confirmEndJourney,
                      ),

                      const SizedBox(height: 30),

                      // Women's Safety Block
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDFA), // Teal 50
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: const Color(0xFFCCFBF1)), // Teal 100
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Text('🛡️',
                                    style: TextStyle(fontSize: 20)),
                                const SizedBox(width: 10),
                                Text("Women's Safety Support",
                                    style: GoogleFonts.poppins(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(
                                            0xFF0F766E))), // Teal 700
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                                "If you feel unsafe, contact the Women's Helpline (1938)",
                                style: GoogleFonts.inter(
                                    fontSize: 13,
                                    color:
                                        const Color(0xFF115E59))), // Teal 800
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: _callHelpline,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor:
                                      const Color(0xFF0D9488), // Teal 600
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10)),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                ),
                                icon: const Icon(Icons.call,
                                    color: Colors.white, size: 18),
                                label: Text('Call 1938 Now',
                                    style: GoogleFonts.inter(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold)),
                              ),
                            ),
                          ],
                        ),
                      )
                    ],
                  ),
                ),
              ),
            ],
          ),

          // SOS Overlay Animation
          if (_showSosOverlay)
            FadeTransition(
              opacity: _sosScaleAnimation,
              child: Container(
                width: double.infinity,
                height: double.infinity,
                color: sosRed.withOpacity(0.9),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.check_circle_outline,
                          color: Colors.white, size: 80),
                      const SizedBox(height: 16),
                      Text('SOS Sent ✓',
                          style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontSize: 32,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Text('Help is on the way',
                          style: GoogleFonts.inter(
                              color: Colors.white, fontSize: 16)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActionCard(
      {required String title,
      required IconData icon,
      required Color iconColor,
      required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgWhite,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 10,
                offset: const Offset(0, 4)),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 16),
            Expanded(
                child: Text(title,
                    style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: textDark))),
            const Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }
}
