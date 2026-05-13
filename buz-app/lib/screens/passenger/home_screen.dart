import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geolocator/geolocator.dart';

import '../../constants.dart';
import '../../services/active_boarding_service.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/geofencing_service.dart';
import '../../services/theme_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/ai_agent_fab.dart';
import '../sos_screen.dart';

class PassengerHomeScreen extends StatefulWidget {
  const PassengerHomeScreen({super.key});

  @override
  State<PassengerHomeScreen> createState() => _PassengerHomeScreenState();
}

class _PassengerHomeScreenState extends State<PassengerHomeScreen>
    with SingleTickerProviderStateMixin {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final ApiService _api = ApiService();
  final AuthService _auth = AuthService();
  final GeofencingService _geofencing = GeofencingService();
  final ActiveBoardingService _activeBoarding = ActiveBoardingService();

  String _userName = '';
  String _userInitial = '';
  List<dynamic> _allStops = [];
  List<dynamic> _availableBuses = [];
  String? _nearestStopId;
  String? _nearestStopName;
  String? _selectedFromStopId;
  String? _selectedToStopId;
  String? _selectedDepartureTime;
  bool _isLoadingStops = true;
  bool _isLoadingNearest = false;
  bool _isLoadingBuses = false;
  String? _stopsError;
  Map<String, dynamic>? _activeJourney;
  bool _isBoardingSheetOpen = false;

  int _currentNavIndex = 0;

  AnimationController? _headerAnimCtrl;
  Animation<double>? _headerFadeAnim;

  bool get _isDarkMode => ThemeService.instance.isDarkMode;
  Color get _pageBg => _isDarkMode ? const Color(0xFF0F172A) : bgSurface;
  Color get _surfaceColor => _isDarkMode ? const Color(0xFF111827) : bgWhite;
  Color get _softSurfaceColor =>
      _isDarkMode ? const Color(0xFF1E293B) : surfaceBlue;
  Color get _primaryTextColor =>
      _isDarkMode ? const Color(0xFFF8FAFC) : textDark;
  Color get _secondaryTextColor =>
      _isDarkMode ? const Color(0xFFCBD5E1) : textMuted;
  Color get _dividerColor =>
      _isDarkMode ? const Color(0xFF334155) : const Color(0xFFF1F5F9);

  @override
  void initState() {
    super.initState();
    _headerAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _headerFadeAnim = CurvedAnimation(
      parent: _headerAnimCtrl!,
      curve: Curves.easeOut,
    );
    _headerAnimCtrl?.forward();
    _loadUserAndData();
  }

  @override
  void dispose() {
    _geofencing.stopMonitoring();
    _headerAnimCtrl?.dispose();
    super.dispose();
  }

  Future<void> _loadUserAndData() async {
    try {
      final user = await _auth.getCurrentUser();
      if (mounted) {
        final name = user?['name'] ?? 'Passenger';
        setState(() {
          _userName = name;
          _userInitial = name.isNotEmpty ? name[0].toUpperCase() : 'P';
        });
      }
      await _loadActiveJourney();
      await _loadAllStops();
      if (!mounted) return;
      unawaited(_fetchNearestStop());
      _startGeofencing();
    } catch (e) {
      debugPrint('[HomeScreen] Error loading home data: $e');
      if (mounted) {
        setState(() {
          _isLoadingStops = false;
          _isLoadingNearest = false;
          _isLoadingBuses = false;
        });
      }
    }
  }

  Future<void> _loadAllStops() async {
    if (mounted) {
      setState(() {
        _isLoadingStops = true;
        _stopsError = null;
      });
    }

    try {
      final stops = await _api.get('/api/search/stops');
      if (mounted) {
        setState(() {
          _allStops = stops is List ? stops : [];
          _isLoadingStops = false;
          _stopsError = _allStops.isEmpty ? 'No bus stops found' : null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingStops = false;
          _stopsError = 'Could not load bus stops';
        });
      }
      debugPrint('[HomeScreen] Error loading stops: $e');
    }
  }

  Future<void> _fetchNearestStop() async {
    if (!mounted) return;
    setState(() => _isLoadingNearest = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception('Location permission not granted');
      }
      final pos = await _getBestKnownPosition();
      final result = await _api.get(
          '/api/search/nearest-stop?lat=${pos.latitude}&lng=${pos.longitude}');
      if (mounted && result != null) {
        setState(() {
          _nearestStopId = result['stopId'];
          _nearestStopName = result['name'];
          _selectedFromStopId = result['stopId'];
          _isLoadingNearest = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (_selectedFromStopId == null && _allStops.isNotEmpty) {
            final firstStop = _allStops.first;
            _nearestStopId = firstStop['id']?.toString();
            _nearestStopName = firstStop['name']?.toString();
            _selectedFromStopId = _nearestStopId;
          }
          _isLoadingNearest = false;
        });
      }
      debugPrint('[HomeScreen] Error fetching nearest stop: $e');
    }
  }

  Future<Position> _getBestKnownPosition() async {
    final lastKnown = await Geolocator.getLastKnownPosition();
    try {
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
      ).timeout(const Duration(seconds: 6));
    } catch (_) {
      if (lastKnown != null) return lastKnown;
      rethrow;
    }
  }

  Future<void> _fetchAvailableBuses() async {
    if (_selectedFromStopId == null || _selectedToStopId == null) return;
    setState(() => _isLoadingBuses = true);
    try {
      final timeQuery = _selectedDepartureTime == null
          ? ''
          : '&time=${Uri.encodeQueryComponent(_selectedDepartureTime!)}';
      final results = await _api.get(
          '/api/search/buses?fromStopId=$_selectedFromStopId&toStopId=$_selectedToStopId$timeQuery');
      if (mounted) {
        setState(() {
          _availableBuses = results is List ? results : [];
          _isLoadingBuses = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingBuses = false);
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
    if (_isBoardingSheetOpen || _activeJourney != null) return;
    _isBoardingSheetOpen = true;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BoardingConfirmationSheet(
        nearbyBuses: nearbyBuses,
        allStops: _allStops,
        geofencingService: _geofencing,
        activeBoardingService: _activeBoarding,
      ),
    ).whenComplete(() {
      _isBoardingSheetOpen = false;
      unawaited(_loadActiveJourney());
    });
  }

  void _resumeActiveJourney() {
    final active = _activeJourney;
    if (active == null) return;
    Navigator.pushNamed(context, '/safety-dashboard', arguments: active)
        .then((_) => _loadActiveJourney());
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

    final fromStop = _allStops.firstWhere((s) => s['id'] == _selectedFromStopId,
        orElse: () => null);
    final toStop = _allStops.firstWhere((s) => s['id'] == _selectedToStopId,
        orElse: () => null);

    Navigator.pushNamed(context, '/bus-results', arguments: {
      'fromStopId': _selectedFromStopId,
      'toStopId': _selectedToStopId,
      'fromStopName': fromStop?['name'] ?? 'From',
      'toStopName': toStop?['name'] ?? 'To',
      'departureTime': _selectedDepartureTime,
    });
  }

  Future<void> _loadActiveJourney() async {
    final active = await _activeBoarding.read();
    if (mounted) {
      setState(() => _activeJourney = active);
    }
  }

  Future<void> _openSearchSheet() async {
    if (_allStops.isEmpty && !_isLoadingStops) {
      await _loadAllStops();
    }
    if (!mounted) return;

    if (_allStops.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_stopsError ?? 'Bus stops are still loading'),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () => unawaited(_loadAllStops()),
          ),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _SearchJourneySheet(
        allStops: _allStops,
        isLoadingStops: _isLoadingStops,
        initialFromId: _selectedFromStopId,
        initialToId: _selectedToStopId,
        nearestStopId: _nearestStopId,
        nearestStopName: _nearestStopName,
        initialDepartureTime: _selectedDepartureTime,
        onSearch: (fromId, toId, departureTime) {
          setState(() {
            _selectedFromStopId = fromId;
            _selectedToStopId = toId;
            _selectedDepartureTime = departureTime;
          });
          unawaited(_fetchAvailableBuses());
          _searchBuses();
        },
      ),
    );
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  String _greetingSubtitle() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Ready for your morning commute?';
    if (hour < 17) return 'Ready for your daily commute?';
    return 'Where are you heading tonight?';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ThemeService.instance,
      builder: (context, _) => Scaffold(
        key: _scaffoldKey,
        backgroundColor: _pageBg,
        drawer: const AppDrawer(),
        body: SafeArea(
          child: Column(
            children: [
              // ── Top App Bar ─────────────────────────────────────────────
              _buildTopBar(),

              // ── Scrollable body ─────────────────────────────────────────
              Expanded(
                child: FadeTransition(
                  opacity: _headerFadeAnim ?? const AlwaysStoppedAnimation(1.0),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Greeting ──────────────────────────────────────
                        _buildGreeting(),

                        // ── Search bar ────────────────────────────────────
                        _buildSearchBar(),

                        if (_activeJourney != null) ...[
                          const SizedBox(height: 14),
                          _buildActiveJourneyPill(),
                        ],

                        const SizedBox(height: 24),

                        // ── Nearby Bus Stops ──────────────────────────────
                        _buildSectionHeader('Nearby Bus Stops', onSeeAll: null),
                        const SizedBox(height: 12),
                        _buildNearbyStopsRow(),

                        const SizedBox(height: 24),

                        // ── Available Buses ───────────────────────────────
                        _buildSectionHeader('Available Buses',
                            onSeeAll:
                                _isLoadingStops ? null : _openSearchSheet),
                        const SizedBox(height: 12),
                        _buildBusList(),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        floatingActionButton: const AiAgentFab(),
        bottomNavigationBar: _buildBottomNav(),
      ),
    );
  }

  // ── Top App Bar ─────────────────────────────────────────────────────────────
  Widget _buildTopBar() {
    return Container(
      color: _surfaceColor,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          // Hamburger
          GestureDetector(
            onTap: () => _scaffoldKey.currentState?.openDrawer(),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _softSurfaceColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child:
                  Icon(Icons.menu_rounded, color: _primaryTextColor, size: 22),
            ),
          ),

          // BuZ logo — center
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  'assets/images/buz_logo.png',
                  width: 28,
                  height: 28,
                ),
                const SizedBox(width: 6),
                Text('BuZ',
                    style: GoogleFonts.poppins(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: _primaryTextColor,
                    )),
              ],
            ),
          ),

          GestureDetector(
            onTap: () async {
              await ThemeService.instance.setDarkMode(!_isDarkMode);
              if (mounted) setState(() {});
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 40,
              height: 40,
              margin: const EdgeInsets.only(right: 10),
              decoration: BoxDecoration(
                color: _softSurfaceColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                _isDarkMode ? Icons.dark_mode_rounded : Icons.wb_sunny_rounded,
                color: _isDarkMode ? primaryLightBlue : warningAmber,
                size: 21,
              ),
            ),
          ),

          // Avatar
          GestureDetector(
            onTap: () => Navigator.pushNamed(context, '/profile'),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: primaryGradient,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: primaryBlue.withOpacity(0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  _userInitial,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Greeting ───────────────────────────────────────────────────────────────
  Widget _buildGreeting() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_greeting()},',
            style: GoogleFonts.inter(
              fontSize: 15,
              color: _secondaryTextColor,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _userName.isNotEmpty ? _userName : 'Passenger',
            style: GoogleFonts.poppins(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: _primaryTextColor,
              height: 1.1,
            ),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
          const SizedBox(height: 4),
          Text(
            _greetingSubtitle(),
            style: GoogleFonts.inter(fontSize: 14, color: _secondaryTextColor),
          ),
        ],
      ),
    );
  }

  // ── Search Bar ─────────────────────────────────────────────────────────────
  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: GestureDetector(
        onTap: _openSearchSheet,
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            color: _surfaceColor,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              const SizedBox(width: 16),
              Icon(Icons.search_rounded, color: _secondaryTextColor, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Where do you want to go?',
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    color: _secondaryTextColor,
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.all(8),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: primaryGradient,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.tune_rounded,
                    color: Colors.white, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Section Header ─────────────────────────────────────────────────────────
  Widget _buildActiveJourneyPill() {
    final busPlate = _activeJourney?['busPlate'] ??
        _activeJourney?['plateNumber'] ??
        'your bus';
    final toStop = _activeJourney?['toStopName'] ?? 'destination';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: InkWell(
        onTap: _resumeActiveJourney,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: _surfaceColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: successGreen.withOpacity(0.35)),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: successGreen.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.directions_bus_rounded,
                    color: successGreen, size: 19),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Your Bus: $busPlate',
                        style: GoogleFonts.inter(
                          color: _primaryTextColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        )),
                    Text('Tap to resume safety dashboard to $toStop',
                        style: GoogleFonts.inter(
                          color: _secondaryTextColor,
                          fontSize: 12,
                        ),
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: _secondaryTextColor),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, {VoidCallback? onSeeAll}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title,
              style: GoogleFonts.poppins(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: _primaryTextColor,
              )),
          if (onSeeAll != null)
            GestureDetector(
              onTap: onSeeAll,
              child: Text('See All',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: primaryBlue,
                    fontWeight: FontWeight.w600,
                  )),
            ),
        ],
      ),
    );
  }

  // ── Nearby Stops Row ───────────────────────────────────────────────────────
  Widget _buildNearbyStopsRow() {
    if (_isLoadingNearest && _allStops.isEmpty) {
      return const SizedBox(
        height: 72,
        child: Center(
          child: CircularProgressIndicator(color: primaryBlue, strokeWidth: 2),
        ),
      );
    }

    final stops = _allStops.take(8).toList();
    if (stops.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            Expanded(
              child: Text(_stopsError ?? 'No stops found',
                  style: GoogleFonts.inter(
                      fontSize: 13, color: _secondaryTextColor)),
            ),
            TextButton(
              onPressed: () => unawaited(_loadAllStops()),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: 72,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(left: 20, right: 8),
        physics: const BouncingScrollPhysics(),
        itemCount: stops.length,
        itemBuilder: (context, i) {
          final stop = stops[i];
          final bool isSelected = stop['id'] == _selectedFromStopId;
          final bool isNearest = stop['id'] == _nearestStopId;
          return GestureDetector(
            onTap: () {
              setState(() => _selectedFromStopId = stop['id']);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(right: 10, bottom: 4, top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                gradient: isSelected ? primaryGradient : null,
                color: isSelected ? null : _surfaceColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected ? Colors.transparent : _dividerColor,
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isSelected
                        ? primaryBlue.withOpacity(0.3)
                        : Colors.black.withOpacity(0.04),
                    blurRadius: 15,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.location_on_rounded,
                          size: 13,
                          color: isSelected
                              ? Colors.white.withOpacity(0.9)
                              : primaryBlue),
                      const SizedBox(width: 4),
                      Text(
                        stop['name'] ?? '—',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isSelected ? Colors.white : _primaryTextColor,
                        ),
                      ),
                    ],
                  ),
                  if (isNearest || isSelected) ...[
                    const SizedBox(height: 2),
                    Text(isNearest ? 'Nearest' : 'Selected',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          color: isSelected
                              ? Colors.white.withOpacity(0.75)
                              : _secondaryTextColor,
                        )),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Bus List ───────────────────────────────────────────────────────────────
  Widget _buildBusList() {
    if (_selectedFromStopId == null) {
      return _buildNoBusesPlaceholder('Select a departure stop to view buses');
    }
    if (_selectedToStopId == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: _buildQuickRouteSelector(),
      );
    }
    if (_isLoadingBuses) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(
          child: CircularProgressIndicator(color: primaryBlue, strokeWidth: 2),
        ),
      );
    }
    if (_availableBuses.isEmpty) {
      return _buildNoBusesPlaceholder('No buses found for this route');
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: _availableBuses.length,
      itemBuilder: (ctx, i) => _buildBusCard(_availableBuses[i]),
    );
  }

  Widget _buildQuickRouteSelector() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _surfaceColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: primaryBlue.withOpacity(0.07),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Plan Your Journey',
              style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _primaryTextColor)),
          const SizedBox(height: 6),
          Text('Select your destination stop to find available buses.',
              style:
                  GoogleFonts.inter(fontSize: 13, color: _secondaryTextColor)),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            height: 48,
            decoration: BoxDecoration(
              gradient: primaryGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: ElevatedButton.icon(
              onPressed: _openSearchSheet,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              icon: const Icon(Icons.search_rounded,
                  color: Colors.white, size: 18),
              label: Text('Search Buses',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  )),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoBusesPlaceholder(String msg) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: _surfaceColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Icon(Icons.directions_bus_outlined,
                size: 52, color: _secondaryTextColor.withOpacity(0.4)),
            const SizedBox(height: 12),
            Text(msg,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    fontSize: 14, color: _secondaryTextColor)),
          ],
        ),
      ),
    );
  }

  Widget _buildBusCard(Map<String, dynamic> bus) {
    final bool hasActiveTrip = bus['tripSessionId'] != null;
    final String busType = bus['type'] ?? 'NON_AC';
    final bool isAC = busType == 'AC';
    final double fare = (bus['fare'] as num?)?.toDouble() ?? 0.0;
    final String routeNum = bus['routeNumber']?.toString() ?? '—';
    final String plate = bus['plateNumber'] ?? '—';
    final String routeName = bus['routeName'] ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: _surfaceColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: primaryBlue.withOpacity(0.07),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: hasActiveTrip
            ? () {
                Navigator.pushNamed(context, '/live-tracking', arguments: {
                  'tripSessionId': bus['tripSessionId'],
                  'busPlate': plate,
                  'routeId': bus['routeId'],
                  'routeName': routeName,
                  'fromStop': {
                    'id': bus['fromStopId'] ?? _selectedFromStopId,
                    'name': bus['fromStopName'] ?? 'From Stop',
                    'lat': bus['fromStopLat'] ?? 0.0,
                    'lng': bus['fromStopLng'] ?? 0.0,
                  },
                  'toStop': {
                    'id': bus['toStopId'] ?? _selectedToStopId,
                    'name': bus['toStopName'] ?? 'To Stop',
                    'lat': bus['toStopLat'] ?? 0.0,
                    'lng': bus['toStopLng'] ?? 0.0,
                  },
                  'fare': fare,
                  'isBoardingConfirmed': false,
                });
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
                    child: Text(routeNum,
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
                        Text(routeName,
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: _primaryTextColor,
                            ),
                            overflow: TextOverflow.ellipsis),
                        Text(plate,
                            style: GoogleFonts.inter(
                                fontSize: 12, color: _secondaryTextColor)),
                      ],
                    ),
                  ),
                  // Type chip
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: isAC ? const Color(0xFFE0F2FE) : _softSurfaceColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(isAC ? '❄️ AC' : 'Non-AC',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: isAC
                              ? const Color(0xFF0369A1)
                              : _secondaryTextColor,
                          fontWeight: FontWeight.w600,
                        )),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Divider
              Container(height: 1, color: _dividerColor),
              const SizedBox(height: 12),

              // Fare + Status row
              Row(
                children: [
                  // Fare
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('FARE',
                          style: GoogleFonts.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: _secondaryTextColor,
                              letterSpacing: 0.8)),
                      Text('LKR ${fare.toStringAsFixed(0)}',
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: successGreen,
                          )),
                    ],
                  ),
                  const SizedBox(width: 20),
                  if (bus['departureTime'] != null) ...[
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('DEPARTS',
                            style: GoogleFonts.inter(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: _secondaryTextColor,
                                letterSpacing: 0.8)),
                        Text(bus['departureTime'].toString(),
                            style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: _primaryTextColor,
                            )),
                      ],
                    ),
                  ],
                  const Spacer(),
                  // Active / status chip
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: hasActiveTrip
                          ? successGreen.withOpacity(0.12)
                          : _softSurfaceColor,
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
                            color: hasActiveTrip ? successGreen : Colors.grey,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          hasActiveTrip ? 'LIVE' : 'SCHEDULED',
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: hasActiveTrip
                                ? successGreen
                                : _secondaryTextColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              if (hasActiveTrip) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pushNamed(context, '/bus-results', arguments: {
                        'fromStopId': _selectedFromStopId,
                        'toStopId': _selectedToStopId,
                        'fromStopName': 'From',
                        'toStopName': 'To',
                      });
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryBlue,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      elevation: 0,
                    ),
                    icon: const Icon(Icons.near_me_rounded,
                        color: Colors.white, size: 16),
                    label: Text('Track Bus',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        )),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ── Bottom Navigation ──────────────────────────────────────────────────────
  Widget _buildBottomNav() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      decoration: BoxDecoration(
        color: _surfaceColor,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 20,
              offset: const Offset(0, 4)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              _buildNavItem(0, Icons.home_rounded, Icons.home_outlined, 'Home'),
              _buildNavItem(
                  1, Icons.near_me_rounded, Icons.near_me_outlined, 'Track'),
              _buildNavItem(2, Icons.confirmation_number_rounded,
                  Icons.confirmation_number_outlined, 'Booking'),
              _buildNavItem(3, Icons.warning_rounded,
                  Icons.health_and_safety_outlined, 'SOS'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(
      int index, IconData activeIcon, IconData inactiveIcon, String label) {
    final bool selected = _currentNavIndex == index;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          switch (index) {
            case 0:
              setState(() => _currentNavIndex = 0);
              break;
            case 1:
              setState(() => _currentNavIndex = index);
              Navigator.pushNamed(context, '/live-tracking').then((_) {
                if (mounted) setState(() => _currentNavIndex = 0);
              });
              break;
            case 2:
              setState(() => _currentNavIndex = index);
              Navigator.pushNamed(context, '/my-bookings').then((_) {
                if (mounted) setState(() => _currentNavIndex = 0);
              });
              break;
            case 3:
              setState(() => _currentNavIndex = index);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SosScreen()),
              ).then((_) {
                if (mounted) setState(() => _currentNavIndex = 0);
              });
              break;
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color:
                selected ? primaryBlue.withOpacity(0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? activeIcon : inactiveIcon,
                color: selected ? primaryBlue : _secondaryTextColor,
                size: 22,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? primaryBlue : _secondaryTextColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Search Journey Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────
class _SearchJourneySheet extends StatefulWidget {
  final List<dynamic> allStops;
  final bool isLoadingStops;
  final String? initialFromId;
  final String? initialToId;
  final String? nearestStopId;
  final String? nearestStopName;
  final String? initialDepartureTime;
  final void Function(String fromId, String toId, String? departureTime)
      onSearch;

  const _SearchJourneySheet({
    required this.allStops,
    required this.isLoadingStops,
    required this.initialFromId,
    required this.initialToId,
    required this.nearestStopId,
    required this.nearestStopName,
    required this.initialDepartureTime,
    required this.onSearch,
  });

  @override
  State<_SearchJourneySheet> createState() => _SearchJourneySheetState();
}

class _SearchJourneySheetState extends State<_SearchJourneySheet> {
  String? _fromId;
  String? _toId;
  TimeOfDay? _departureTime;

  @override
  void initState() {
    super.initState();
    _fromId = widget.initialFromId;
    _toId = widget.initialToId;
    _departureTime = _parseTime(widget.initialDepartureTime);
  }

  TimeOfDay? _parseTime(String? value) {
    if (value == null || value.isEmpty) return null;
    final parts = value.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  String _formatTimeForQuery(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  Future<void> _pickDepartureTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _departureTime ?? TimeOfDay.now(),
    );
    if (picked != null) {
      setState(() => _departureTime = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 20),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: primaryGradient,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.search_rounded,
                      color: Colors.white, size: 18),
                ),
                const SizedBox(width: 12),
                Text('Plan Your Journey',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: textDark,
                    )),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // From stop
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: _buildStopDropdown(
              label: 'FROM',
              icon: Icons.radio_button_checked_rounded,
              iconColor: primaryBlue,
              value: _fromId,
              excludeId: _toId,
              onChanged: (val) => setState(() => _fromId = val),
              hint: 'Select departure stop',
            ),
          ),
          const SizedBox(height: 8),
          // Swap button
          Padding(
            padding: const EdgeInsets.only(left: 56),
            child: GestureDetector(
              onTap: () => setState(() {
                final tmp = _fromId;
                _fromId = _toId;
                _toId = tmp;
              }),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: surfaceBlue,
                  shape: BoxShape.circle,
                  border: Border.all(color: primaryBlue.withOpacity(0.2)),
                ),
                child: const Icon(Icons.swap_vert_rounded,
                    color: primaryBlue, size: 18),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // To stop
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: _buildStopDropdown(
              label: 'TO',
              icon: Icons.location_on_rounded,
              iconColor: sosRed,
              value: _toId,
              excludeId: _fromId,
              onChanged: (val) => setState(() => _toId = val),
              hint: 'Select destination stop',
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: _buildTimeSelector(),
          ),
          const SizedBox(height: 24),

          // Search button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: (_fromId != null && _toId != null)
                    ? () {
                        Navigator.pop(context);
                        widget.onSearch(
                          _fromId!,
                          _toId!,
                          _departureTime == null
                              ? null
                              : _formatTimeForQuery(_departureTime!),
                        );
                      }
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryBlue,
                  disabledBackgroundColor: surfaceBlue,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                icon: const Icon(Icons.search_rounded, color: Colors.white),
                label: Text('Search Buses',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    )),
              ),
            ),
          ),
          const SizedBox(height: 28),
        ],
      ),
    );
  }

  Widget _buildTimeSelector() {
    final label = _departureTime == null
        ? 'Any time'
        : _departureTime!.format(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.schedule_rounded, size: 14, color: primaryBlue),
            const SizedBox(width: 6),
            Text('TIME',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: textMuted,
                  letterSpacing: 1,
                )),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: _pickDepartureTime,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: surfaceBlue,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.access_time_rounded,
                          size: 18, color: textMuted),
                      const SizedBox(width: 10),
                      Text(label,
                          style: GoogleFonts.inter(
                              color: textDark, fontSize: 14)),
                    ],
                  ),
                ),
              ),
            ),
            if (_departureTime != null) ...[
              const SizedBox(width: 8),
              IconButton(
                onPressed: () => setState(() => _departureTime = null),
                icon: Icon(Icons.close_rounded, color: textMuted),
                tooltip: 'Clear time',
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildStopDropdown({
    required String label,
    required IconData icon,
    required Color iconColor,
    required String? value,
    required String? excludeId,
    required ValueChanged<String?> onChanged,
    required String hint,
  }) {
    if (widget.isLoadingStops) {
      return Container(
        height: 52,
        decoration: BoxDecoration(
          color: surfaceBlue,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Center(
            child:
                CircularProgressIndicator(color: primaryBlue, strokeWidth: 2)),
      );
    }

    final excludedStopName = widget.allStops
        .where((s) => s['id'] == excludeId)
        .map((s) => s['name']?.toString())
        .firstOrNull;
    final stopsByName = <String, Map<String, dynamic>>{};
    for (final stop in widget.allStops.cast<Map<String, dynamic>>()) {
      final name = stop['name']?.toString();
      if (name == null || name == excludedStopName) continue;
      stopsByName.putIfAbsent(name, () => stop);
    }
    final stops = stopsByName.values.toList()
      ..sort((a, b) => a['name'].toString().compareTo(b['name'].toString()));
    final Map<String, dynamic>? initial = widget.allStops
        .cast<Map<String, dynamic>>()
        .where((s) => s['id'] == value)
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: iconColor),
            const SizedBox(width: 6),
            Text(label,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: textMuted,
                  letterSpacing: 1,
                )),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          key: ValueKey('sheet_${label}_$value'),
          child: Autocomplete<Map<String, dynamic>>(
            initialValue: TextEditingValue(text: initial?['name'] ?? ''),
            displayStringForOption: (o) => o['name'] as String,
            optionsBuilder: (tv) {
              if (tv.text.isEmpty) return stops;
              return stops.where((s) => s['name']
                  .toString()
                  .toLowerCase()
                  .contains(tv.text.toLowerCase()));
            },
            onSelected: (sel) => onChanged(sel['id'] as String),
            fieldViewBuilder: (ctx, ctrl, fn, _) => TextField(
              controller: ctrl,
              focusNode: fn,
              style: GoogleFonts.inter(color: textDark, fontSize: 14),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: GoogleFonts.inter(color: textMuted, fontSize: 14),
                filled: true,
                fillColor: surfaceBlue,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: primaryBlue, width: 1.5),
                ),
              ),
            ),
            optionsViewBuilder: (ctx, onSel, opts) => Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 4.0,
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 200.0,
                  width: MediaQuery.of(ctx).size.width - 48,
                  child: ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: opts.length,
                    itemBuilder: (ctx2, i) {
                      final opt = opts.elementAt(i);
                      return ListTile(
                        leading: const Icon(Icons.location_on_rounded,
                            color: primaryBlue, size: 18),
                        title: Text(opt['name'],
                            style: GoogleFonts.inter(
                                fontSize: 14, color: textDark)),
                        onTap: () => onSel(opt),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Boarding Confirmation Modal Sheet (unchanged logic, updated style)
// ─────────────────────────────────────────────────────────────────────────────
class BoardingConfirmationSheet extends StatefulWidget {
  final List<dynamic> nearbyBuses;
  final List<dynamic> allStops;
  final GeofencingService geofencingService;
  final ActiveBoardingService activeBoardingService;

  const BoardingConfirmationSheet({
    super.key,
    required this.nearbyBuses,
    required this.allStops,
    required this.geofencingService,
    required this.activeBoardingService,
  });

  @override
  State<BoardingConfirmationSheet> createState() =>
      _BoardingConfirmationSheetState();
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
    final routeId = bus['routeId']?.toString();
    final routeStops = routeId == null
        ? widget.allStops
        : widget.allStops
            .where((stop) => stop['routeId']?.toString() == routeId)
            .toList();
    setState(() {
      _routeStops = routeStops
        ..sort((a, b) => (a['sequence'] as int? ?? 0)
            .compareTo(b['sequence'] as int? ?? 0));
      _loadingStops = false;
    });
  }

  Future<void> _confirmBoarding() async {
    if (_selectedBus == null || _selectedToStopId == null) return;
    setState(() => _isConfirming = true);
    try {
      final user = await _auth.getCurrentUser();
      final userId = user?['id'];
      final fromStopId =
          await _findNearestStopId(routeId: _selectedBus!['routeId']);
      final toStop = _routeStops.cast<Map<String, dynamic>>().firstWhere(
            (stop) => stop['id'] == _selectedToStopId,
            orElse: () => <String, dynamic>{},
          );
      final activeJourney = <String, dynamic>{
        'boardingSessionId': null,
        'tripSessionId': _selectedBus!['tripSessionId'],
        'busId': _selectedBus!['busId'],
        'busPlate': _selectedBus!['busPlate'] ?? _selectedBus!['plateNumber'],
        'routeName': _selectedBus!['routeName'],
        'fromStopId': fromStopId,
        'toStopId': _selectedToStopId,
        'toStopName': toStop['name'] ?? 'Destination',
        'fare': _selectedBus!['fare'] ?? 0,
      };
      final result = await _api.post('/api/trips/confirm-boarding', {
        'userId': userId,
        'tripSessionId': _selectedBus!['tripSessionId'],
        'fromStopId': fromStopId,
        'toStopId': _selectedToStopId,
      });
      final boardingSessionId = result['boardingSessionId'];
      activeJourney['boardingSessionId'] = boardingSessionId;
      await widget.activeBoardingService.save(activeJourney);
      widget.geofencingService.stopMonitoring();
      if (mounted) {
        Navigator.pop(context);
        Navigator.pushNamed(context, '/safety-dashboard',
            arguments: activeJourney);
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

  Future<String?> _findNearestStopId({dynamic routeId}) async {
    try {
      final pos = await Geolocator.getCurrentPosition();
      final scopedStops = widget.allStops
          .where((stop) => routeId == null
              ? true
              : stop['routeId']?.toString() == routeId.toString())
          .toList();
      if (scopedStops.isNotEmpty) {
        scopedStops.sort((a, b) {
          final aDistance = Geolocator.distanceBetween(
            pos.latitude,
            pos.longitude,
            (a['latitude'] as num).toDouble(),
            (a['longitude'] as num).toDouble(),
          );
          final bDistance = Geolocator.distanceBetween(
            pos.latitude,
            pos.longitude,
            (b['latitude'] as num).toDouble(),
            (b['longitude'] as num).toDouble(),
          );
          return aDistance.compareTo(bDistance);
        });
        return scopedStops.first['id'];
      }
    } catch (_) {
      // Fall through to the route-agnostic API fallback.
    }

    try {
      final pos = await Geolocator.getCurrentPosition();
      final result = await _api.get(
          '/api/search/nearest-stop?lat=${pos.latitude}&lng=${pos.longitude}');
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
        decoration: BoxDecoration(
          color: bgWhite,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 24),
              decoration: const BoxDecoration(
                gradient: primaryGradient,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.location_on_rounded,
                      color: Colors.white, size: 20),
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
                        style:
                            GoogleFonts.inter(fontSize: 15, color: textMuted)),
                    const SizedBox(height: 12),
                    _buildBusCard(widget.nearbyBuses[0], selected: true),
                  ] else ...[
                    Text('Select your bus:',
                        style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: textDark)),
                    const SizedBox(height: 12),
                    ...widget.nearbyBuses.map((bus) => _buildBusCard(
                          bus,
                          selected: _selectedBus != null &&
                              _selectedBus!['tripSessionId'] ==
                                  bus['tripSessionId'],
                          onTap: () =>
                              _selectBus(Map<String, dynamic>.from(bus)),
                        )),
                  ],
                  if (_selectedBus != null) ...[
                    const SizedBox(height: 20),
                    Text('Select your destination',
                        style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: textDark)),
                    const SizedBox(height: 10),
                    if (_loadingStops)
                      const Center(child: CircularProgressIndicator())
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: surfaceBlue,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: surfaceBlue),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            hint: Text('Choose destination stop',
                                style: GoogleFonts.inter(
                                    color: textMuted, fontSize: 14)),
                            value: _selectedToStopId,
                            style: GoogleFonts.inter(
                                color: textDark, fontSize: 14),
                            icon: const Icon(Icons.keyboard_arrow_down_rounded,
                                color: primaryBlue),
                            onChanged: (val) =>
                                setState(() => _selectedToStopId = val),
                            items: _routeStops
                                .map<DropdownMenuItem<String>>(
                                    (s) => DropdownMenuItem<String>(
                                          value: s['id'] as String,
                                          child: Text(s['name'] as String),
                                        ))
                                .toList(),
                          ),
                        ),
                      ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: (_selectedToStopId == null || _isConfirming)
                            ? null
                            : _confirmBoarding,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryBlue,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                          elevation: 0,
                        ),
                        child: _isConfirming
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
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
                            style: GoogleFonts.inter(
                                color: textMuted, fontSize: 15)),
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

  Widget _buildBusCard(dynamic bus,
      {bool selected = false, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected ? primaryBlue.withOpacity(0.04) : bgWhite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? primaryBlue : surfaceBlue,
            width: selected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                gradient: primaryGradient,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(bus['routeNumber']?.toString() ?? '—',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  )),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(bus['busPlate'] ?? bus['plateNumber'] ?? '—',
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: textDark)),
                  Text(bus['routeName'] ?? '—',
                      style: GoogleFonts.inter(fontSize: 13, color: textMuted)),
                ],
              ),
            ),
            if (selected)
              const Icon(Icons.check_circle_rounded,
                  color: primaryBlue, size: 22),
          ],
        ),
      ),
    );
  }
}
