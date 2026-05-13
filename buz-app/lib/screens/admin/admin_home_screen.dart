import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../../constants.dart';
import '../../services/api_service.dart';
import '../../services/backend_client.dart';
import '../../widgets/portal_app_bar.dart';

class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  final ApiService _api = ApiService();
  IO.Socket? _alertSocket;

  int _pendingBuses = 0;
  int _pendingDrivers = 0;
  int _activeTrips = 0;
  int _totalRoutes = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchStats().whenComplete(() {
      if (mounted) _connectAdminAlerts();
    });
  }

  @override
  void dispose() {
    _alertSocket?.disconnect();
    _alertSocket?.dispose();
    super.dispose();
  }

  void _connectAdminAlerts() {
    _alertSocket?.disconnect();
    _alertSocket?.dispose();

    _alertSocket = IO.io(
      BackendClient.lastSuccessfulBaseUrl ?? SOCKET_URL,
      <String, dynamic>{
        'transports': ['websocket'],
        'autoConnect': false,
        'reconnection': true,
      },
    );

    _alertSocket!.onConnect((_) {
      _alertSocket!.emit('join-admin-alerts');
    });

    _alertSocket!.on('sos_alert', (data) {
      if (!mounted) return;
      final busPlate = data is Map ? data['busPlate'] : null;
      final routeName = data is Map ? data['routeName'] : null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: sosRed,
          content: Text(
            'SOS alert: ${busPlate ?? 'Bus'} ${routeName == null ? '' : 'on $routeName'}',
            style: GoogleFonts.inter(color: Colors.white),
          ),
          action: SnackBarAction(
            label: 'View',
            textColor: Colors.white,
            onPressed: () => Navigator.pushNamed(context, '/active-buses'),
          ),
        ),
      );
    });

    _alertSocket!.connect();
  }

  Future<void> _fetchStats() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        _api.get('/api/admin/pending-buses'),
        _api.get('/api/admin/pending-drivers'),
        _api.get('/api/trips/active'),
        _api.get('/api/admin/routes'),
      ]);

      if (mounted) {
        setState(() {
          _pendingBuses = (results[0] as List).length;
          _pendingDrivers = (results[1] as List).length;
          _activeTrips = (results[2] as List).length;
          _totalRoutes = (results[3] as List).length;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: surfaceBlue,
      appBar: PortalAppBar(title: 'Admin Panel'),
      body: RefreshIndicator(
        onRefresh: _fetchStats,
        color: primaryBlue,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('System Overview',
                  style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: textDark)),
              const SizedBox(height: 16),

              // ── Stats Grid ──────────────────────────────────────────────
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                childAspectRatio: 1.3,
                children: [
                  _buildStatCard(
                      'Pending Buses', _pendingBuses, Icons.directions_bus),
                  _buildStatCard(
                      'Pending Drivers', _pendingDrivers, Icons.person_add),
                  _buildStatCard(
                      'Active Trips', _activeTrips, Icons.local_activity),
                  _buildStatCard('Total Routes', _totalRoutes, Icons.alt_route),
                ],
              ),

              const SizedBox(height: 32),
              Text('Management',
                  style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: textDark)),
              const SizedBox(height: 16),

              // ── Navigation Buttons ──────────────────────────────────────
              _buildNavButton(
                title: 'Approvals',
                subtitle: 'Manage bus and driver registrations',
                icon: Icons.check_circle_outline,
                route: '/approvals',
              ),
              _buildNavButton(
                title: 'Routes & Fares',
                subtitle: 'View and update route network',
                icon: Icons.map_outlined,
                route: '/routes',
              ),
              _buildNavButton(
                title: 'Fleet Management',
                subtitle: 'Edit buses, drivers, passwords and PINs',
                icon: Icons.manage_accounts_outlined,
                route: '/fleet-management',
              ),
              _buildNavButton(
                title: 'Active Buses',
                subtitle: 'Live monitor active trip sessions',
                icon: Icons.radar,
                route: '/active-buses',
              ),
              _buildNavButton(
                title: 'Complaints',
                subtitle: 'Review passenger feedback & safety',
                icon: Icons.report_problem_outlined,
                route: '/complaints',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(String title, int count, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: primaryBlue, size: 24),
          const SizedBox(height: 8),
          _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : Text(count.toString(),
                  style: GoogleFonts.poppins(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: textDark)),
          Text(title,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 12, color: textMuted)),
        ],
      ),
    );
  }

  Widget _buildNavButton(
      {required String title,
      required String subtitle,
      required IconData icon,
      required String route}) {
    return GestureDetector(
      onTap: () =>
          Navigator.pushNamed(context, route).then((_) => _fetchStats()),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgWhite,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: primaryBlue.withOpacity(0.1)),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.02),
                blurRadius: 8,
                offset: const Offset(0, 2))
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: primaryBlue.withOpacity(0.1), shape: BoxShape.circle),
              child: Icon(icon, color: primaryBlue, size: 20),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: textDark)),
                  Text(subtitle,
                      style: GoogleFonts.inter(fontSize: 12, color: textMuted)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }
}
