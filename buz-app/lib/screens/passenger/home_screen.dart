import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geolocator/geolocator.dart';

import '../../constants.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/geofencing_service.dart';

class PassengerHomeScreen extends StatefulWidget {
  const PassengerHomeScreen({super.key});

  @override
  State<PassengerHomeScreen> createState() => _PassengerHomeScreenState();
}

class _PassengerHomeScreenState extends State<PassengerHomeScreen> {
  final ApiService _api = ApiService();
  final AuthService _auth = AuthService();
  final GeofencingService _geofencing = GeofencingService();

  String _userName = '';
  List<dynamic> _allStops = [];
  String? _nearestStopId;
  String? _nearestStopName;
  String? _selectedFromStopId;
  String? _selectedToStopId;
  bool _isLoadingStops = true;
  bool _isLoadingNearest = false;
  bool _isSearching = false;

  int _currentNavIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadUserAndData();
  }

  @override
  void dispose() {
    _geofencing.stopMonitoring();
    super.dispose();
  }

  Future<void> _loadUserAndData() async {
    final user = await _auth.getCurrentUser();
    if (mounted) {
      setState(() => _userName = user?['name'] ?? 'Passenger');
    }
    await _loadAllStops();
    await _fetchNearestStop();
    _startGeofencing();
  }

  Future<void> _loadAllStops() async {
    try {
      final stops = await _api.get('/api/search/stops');
      if (mounted) {
        setState(() {
          _allStops = stops is List ? stops : [];
          _isLoadingStops = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingStops = false);
      debugPrint('[HomeScreen] Error loading stops: $e');
    }
  }

  Future<void> _fetchNearestStop() async {
    setState(() => _isLoadingNearest = true);
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
      final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      final result = await _api.get('/api/search/nearest-stop?lat=${pos.latitude}&lng=${pos.longitude}');

      if (mounted && result != null) {
        setState(() {
          _nearestStopId = result['stopId'];
          _nearestStopName = result['name'];
          _selectedFromStopId = result['stopId'];
          _isLoadingNearest = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingNearest = false);
      debugPrint('[HomeScreen] Error fetching nearest stop: $e');
    }
  }

  void _startGeofencing() {
    _geofencing.startMonitoring(
      onBusNearby: (nearbyBuses) {
        if (!mounted) return;
        _showBoardingConfirmation(nearbyBuses);
      },
    );
  }

  void _showBoardingConfirmation(List<dynamic> nearbyBuses) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BoardingConfirmationSheet(
        nearbyBuses: nearbyBuses,
        allStops: _allStops,
        geofencingService: _geofencing,
      ),
    );
  }

  void _searchBuses() {
    if (_selectedFromStopId == null || _selectedToStopId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select both From and To stops')),
      );
      return;
    }
    if (_selectedFromStopId == _selectedToStopId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('From and To stops cannot be the same')),
      );
      return;
    }

    final fromStop = _allStops.firstWhere((s) => s['id'] == _selectedFromStopId, orElse: () => null);
    final toStop = _allStops.firstWhere((s) => s['id'] == _selectedToStopId, orElse: () => null);

    Navigator.pushNamed(context, '/bus-results', arguments: {
      'fromStopId': _selectedFromStopId,
      'toStopId': _selectedToStopId,
      'fromStopName': fromStop?['name'] ?? 'From',
      'toStopName': toStop?['name'] ?? 'To',
    });
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: surfaceBlue,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Blue Header ───────────────────────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF1D4ED8), primaryBlue],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(28),
                  bottomRight: Radius.circular(28),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text('${_greeting()}, $_userName 👋',
                          style: GoogleFonts.poppins(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.logout, color: Colors.white, size: 24),
                        onPressed: () async {
                          await _auth.logout();
                          if (mounted) Navigator.pushReplacementNamed(context, '/login');
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('Where are you going today?',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      color: Colors.white.withOpacity(0.85),
                    )),
                  const SizedBox(height: 16),
                  // Nearest stop chip
                  if (_isLoadingNearest)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 14, height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          ),
                          const SizedBox(width: 8),
                          Text('Finding nearest stop…',
                            style: GoogleFonts.inter(color: Colors.white, fontSize: 13)),
                        ],
                      ),
                    )
                  else if (_nearestStopName != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.location_on, color: Colors.white, size: 16),
                          const SizedBox(width: 6),
                          Text('Nearest stop: $_nearestStopName',
                            style: GoogleFonts.inter(color: Colors.white, fontSize: 13,
                              fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            // ── Search Card ───────────────────────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    Text('Plan Your Journey',
                      style: GoogleFonts.poppins(
                        fontSize: 18, fontWeight: FontWeight.w600, color: textDark)),
                    const SizedBox(height: 16),

                    // Search card
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: bgWhite,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: primaryBlue.withOpacity(0.08),
                            blurRadius: 20,
                            offset: const Offset(0, 4),
                          )
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // FROM stop
                          _buildDropdownLabel('From', Icons.radio_button_checked, primaryBlue),
                          const SizedBox(height: 8),
                          _buildStopDropdown(
                            hint: 'Select departure stop',
                            value: _selectedFromStopId,
                            onChanged: (val) => setState(() => _selectedFromStopId = val),
                            excludeId: _selectedToStopId,
                          ),

                          const SizedBox(height: 4),
                          // Swap divider
                          Center(
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 8),
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: surfaceBlue,
                                shape: BoxShape.circle,
                                border: Border.all(color: primaryBlue.withOpacity(0.2)),
                              ),
                              child: const Icon(Icons.swap_vert, color: primaryBlue, size: 20),
                            ),
                          ),

                          // TO stop
                          _buildDropdownLabel('To', Icons.location_on, sosRed),
                          const SizedBox(height: 8),
                          _buildStopDropdown(
                            hint: 'Select destination stop',
                            value: _selectedToStopId,
                            onChanged: (val) => setState(() => _selectedToStopId = val),
                            excludeId: _selectedFromStopId,
                          ),

                          const SizedBox(height: 24),

                          // Search button
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton.icon(
                              onPressed: _isLoadingStops ? null : _searchBuses,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryBlue,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 0,
                              ),
                              icon: const Icon(Icons.search, color: Colors.white),
                              label: Text('Search Buses',
                                style: GoogleFonts.inter(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                )),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Quick tip
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: primaryBlue.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: primaryBlue.withOpacity(0.1)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline, color: primaryBlue, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Geofencing is active. You\'ll be notified when a nearby bus is detected.',
                              style: GoogleFonts.inter(fontSize: 13, color: textMuted),
                            ),
                          )
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildDropdownLabel(String label, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Text(label, style: GoogleFonts.inter(
          fontSize: 13, fontWeight: FontWeight.w600,
          color: textMuted, letterSpacing: 0.5)),
      ],
    );
  }

  Widget _buildStopDropdown({
    required String hint,
    required String? value,
    required ValueChanged<String?> onChanged,
    String? excludeId,
  }) {
    if (_isLoadingStops) {
      return Container(
        height: 52,
        decoration: BoxDecoration(
          color: surfaceBlue,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }

    final stops = _allStops.where((s) => s['id'] != excludeId).cast<Map<String, dynamic>>().toList();
    final Map<String, dynamic>? initialStop = stops.where((s) => s['id'] == value).firstOrNull;

    return Container(
      key: ValueKey('dropdown_${hint}_$value'),
      child: Autocomplete<Map<String, dynamic>>(
        initialValue: TextEditingValue(text: initialStop?['name'] ?? ''),
        displayStringForOption: (option) => option['name'] as String,
        optionsBuilder: (TextEditingValue textEditingValue) {
          if (textEditingValue.text.isEmpty) {
            return stops;
          }
          return stops.where((stop) {
            return stop['name'].toString().toLowerCase().contains(textEditingValue.text.toLowerCase());
          });
        },
        onSelected: (Map<String, dynamic> selection) {
          onChanged(selection['id'] as String);
        },
        fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
          return TextField(
            controller: controller,
            focusNode: focusNode,
            style: GoogleFonts.inter(color: textDark, fontSize: 14),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: GoogleFonts.inter(color: textMuted, fontSize: 14),
              filled: true,
              fillColor: surfaceBlue,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: primaryBlue),
              ),
            ),
          );
        },
        optionsViewBuilder: (context, onSelected, options) {
          return Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 4.0,
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                height: 200.0,
                width: MediaQuery.of(context).size.width - 40,
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: options.length,
                  itemBuilder: (BuildContext context, int index) {
                    final option = options.elementAt(index);
                    return ListTile(
                      title: Text(option['name'], style: GoogleFonts.inter(fontSize: 14)),
                      onTap: () => onSelected(option),
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      decoration: BoxDecoration(
        color: bgWhite,
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 10, offset: const Offset(0, -2)),
        ],
      ),
      child: BottomNavigationBar(
        currentIndex: _currentNavIndex,
        type: BottomNavigationBarType.fixed,
        backgroundColor: bgWhite,
        selectedItemColor: primaryBlue,
        unselectedItemColor: textMuted,
        selectedLabelStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 11),
        unselectedLabelStyle: GoogleFonts.inter(fontSize: 11),
        elevation: 0,
        onTap: (idx) {
          setState(() => _currentNavIndex = idx);
          switch (idx) {
            case 0:
              break; // already home
            case 1:
              Navigator.pushNamed(context, '/my-bookings');
              break;
            case 2:
              Navigator.pushNamed(context, '/chatbot');
              break;
            case 3:
              Navigator.pushNamed(context, '/history');
              break;
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.book_online_rounded), label: 'Bookings'),
          BottomNavigationBarItem(icon: Icon(Icons.chat_bubble_rounded), label: 'Chatbot'),
          BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'History'),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Boarding Confirmation Modal Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────
class BoardingConfirmationSheet extends StatefulWidget {
  final List<dynamic> nearbyBuses;
  final List<dynamic> allStops;
  final GeofencingService geofencingService;

  const BoardingConfirmationSheet({
    super.key,
    required this.nearbyBuses,
    required this.allStops,
    required this.geofencingService,
  });

  @override
  State<BoardingConfirmationSheet> createState() => _BoardingConfirmationSheetState();
}

class _BoardingConfirmationSheetState extends State<BoardingConfirmationSheet> {
  final ApiService _api = ApiService();
  final AuthService _auth = AuthService();

  Map<String, dynamic>? _selectedBus;
  String? _selectedToStopId;
  List<dynamic> _routeStops = [];
  bool _isConfirming = false;
  bool _loadingStops = false;

  @override
  void initState() {
    super.initState();
    if (widget.nearbyBuses.length == 1) {
      _selectBus(widget.nearbyBuses[0]);
    }
  }

  Future<void> _selectBus(Map<String, dynamic> bus) async {
    setState(() {
      _selectedBus = bus;
      _selectedToStopId = null;
      _loadingStops = true;
    });

    // Filter stops to this bus's route
    final routeStops = widget.allStops.where((s) {
      // We need to get which route this trip is on — use busPlate hint to check
      // We use the tripSessionId from the bus card and filter from allStops
      // In a real integration, we'd look up the route from tripSessionId
      // For now we show all stops and let user pick
      return true;
    }).toList();

    setState(() {
      _routeStops = routeStops;
      _loadingStops = false;
    });
  }

  Future<void> _confirmBoarding() async {
    if (_selectedBus == null || _selectedToStopId == null) return;
    setState(() => _isConfirming = true);

    try {
      final user = await _auth.getCurrentUser();
      final userId = user?['id'];

      // Find nearest stop as fromStop
      final fromStopId = await _findNearestStopId();

      final result = await _api.post('/api/trips/confirm-boarding', {
        'userId': userId,
        'tripSessionId': _selectedBus!['tripSessionId'],
        'fromStopId': fromStopId,
        'toStopId': _selectedToStopId,
      });

      final boardingSessionId = result['boardingSessionId'];

      widget.geofencingService.stopMonitoring(); // Stop detecting buses since we boarded

      if (mounted) {
        Navigator.pop(context); // close sheet
        Navigator.pushNamed(context, '/safety-dashboard', arguments: {
          'boardingSessionId': boardingSessionId,
          'tripSessionId': _selectedBus!['tripSessionId'],
          'busPlate': _selectedBus!['busPlate'],
          'routeName': _selectedBus!['routeName'],
          'toStopId': _selectedToStopId,
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isConfirming = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not confirm boarding: $e')),
        );
      }
    }
  }

  Future<String?> _findNearestStopId() async {
    try {
      final pos = await Geolocator.getCurrentPosition();
      final result = await _api.get('/api/search/nearest-stop?lat=${pos.latitude}&lng=${pos.longitude}');
      return result?['stopId'];
    } catch (_) {
      return widget.allStops.isNotEmpty ? widget.allStops[0]['id'] : null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      minChildSize: 0.4,
      builder: (ctx, scrollCtrl) => Container(
        decoration: const BoxDecoration(
          color: bgWhite,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Blue top bar
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 24),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF1D4ED8), primaryBlue],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.location_on, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Text('Nearby Bus Detected 📍',
                    style: GoogleFonts.poppins(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    )),
                ],
              ),
            ),

            Expanded(
              child: ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.all(20),
                children: [
                  if (widget.nearbyBuses.length == 1) ...[
                    Text('Are you boarding this bus?',
                      style: GoogleFonts.inter(fontSize: 15, color: textMuted)),
                    const SizedBox(height: 12),
                    _buildBusCard(widget.nearbyBuses[0], selected: true),
                  ] else ...[
                    Text('Select your bus:',
                      style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w600, color: textDark)),
                    const SizedBox(height: 12),
                    ...widget.nearbyBuses.map((bus) => _buildBusCard(
                      bus,
                      selected: _selectedBus != null && _selectedBus!['tripSessionId'] == bus['tripSessionId'],
                      onTap: () => _selectBus(Map<String, dynamic>.from(bus)),
                    )),
                  ],
                  if (_selectedBus != null) ...[
                    const SizedBox(height: 20),
                    Text('Select your destination',
                      style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600, color: textDark)),
                    const SizedBox(height: 10),
                    if (_loadingStops)
                      const Center(child: CircularProgressIndicator())
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: surfaceBlue,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            hint: Text('Choose destination stop',
                              style: GoogleFonts.inter(color: textMuted, fontSize: 14)),
                            value: _selectedToStopId,
                            style: GoogleFonts.inter(color: textDark, fontSize: 14),
                            icon: const Icon(Icons.keyboard_arrow_down, color: primaryBlue),
                            onChanged: (val) => setState(() => _selectedToStopId = val),
                            items: _routeStops.map<DropdownMenuItem<String>>((s) {
                              return DropdownMenuItem<String>(
                                value: s['id'] as String,
                                child: Text(s['name'] as String),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: (_selectedToStopId == null || _isConfirming) ? null : _confirmBoarding,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryBlue,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                        child: _isConfirming
                            ? const SizedBox(width: 22, height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Text('Confirm Boarding',
                                style: GoogleFonts.inter(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                )),
                      ),
                    ),
                  ],
                  if (widget.nearbyBuses.length == 1 && _selectedBus == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text('Not my bus',
                          style: GoogleFonts.inter(color: textMuted, fontSize: 15)),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBusCard(dynamic bus, {bool selected = false, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected ? primaryBlue.withOpacity(0.06) : bgWhite,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? primaryBlue : Colors.grey.shade200,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: primaryBlue,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(bus['routeNumber']?.toString() ?? '—',
                style: GoogleFonts.inter(
                  color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(bus['busPlate'] ?? bus['plateNumber'] ?? '—',
                    style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 15, color: textDark)),
                  Text(bus['routeName'] ?? '—',
                    style: GoogleFonts.inter(fontSize: 13, color: textMuted)),
                ],
              ),
            ),
            if (bus['distanceMetres'] != null)
              Text('${bus['distanceMetres']}m',
                style: GoogleFonts.inter(
                  color: successGreen, fontWeight: FontWeight.w600, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}
