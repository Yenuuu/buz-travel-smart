// Purpose: Builds the Owner Home screen for the owner area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../constants.dart';
import '../../services/api_service.dart';
import '../../widgets/portal_app_bar.dart';

class OwnerHomeScreen extends StatefulWidget {
  const OwnerHomeScreen({super.key});

  @override
  State<OwnerHomeScreen> createState() => _OwnerHomeScreenState();
}

class _OwnerHomeScreenState extends State<OwnerHomeScreen> {
  final ApiService _apiService = ApiService();
  List _buses = [];
  List _drivers = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    try {
      final buses = await _apiService.get('/api/owner/my-buses');
      final drivers = await _apiService.get('/api/owner/my-drivers');
      setState(() {
        _buses = buses;
        _drivers = drivers;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
        setState(() => _isLoading = false);
      }
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'APPROVED':
        return successGreen;
      case 'REJECTED':
        return sosRed;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      backgroundColor: bgSurface,
      appBar: PortalAppBar(title: 'Owner Dashboard'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader("My Buses"),
            const SizedBox(height: 8),
            ..._buses.map((bus) => _buildBusCard(bus)).toList(),
            if (_buses.isEmpty) const Text("No buses registered yet."),
            const SizedBox(height: 24),
            _buildSectionHeader("My Drivers"),
            const SizedBox(height: 8),
            ..._drivers.map((driver) => _buildDriverCard(driver)).toList(),
            if (_drivers.isEmpty) const Text("No drivers registered yet."),
            const SizedBox(height: 32),
            _buildActionButton("Register New Bus", Icons.bus_alert, () {
              Navigator.pushNamed(context, '/register-bus')
                  .then((_) => _fetchData());
            }),
            const SizedBox(height: 12),
            _buildActionButton("Register New Driver", Icons.person_add, () {
              Navigator.pushNamed(context, '/register-driver')
                  .then((_) => _fetchData());
            }),
            const SizedBox(height: 48),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFEF3C7)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline_rounded,
                      color: Color(0xFFD97706), size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "For any modifications to approved records, please contact BuZ Administration.",
                          style: GoogleFonts.inter(
                              color: const Color(0xFF92400E),
                              fontSize: 13,
                              fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 10),
                        _buildAdminContactLine(
                            Icons.location_on_outlined, buzAdminLocation),
                        _buildAdminContactLine(
                            Icons.phone_outlined, buzAdminContactNo),
                        _buildAdminContactLine(
                            Icons.alternate_email_rounded, buzAdminEmail),
                      ],
                    ),
                  ),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildAdminContactLine(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(icon, size: 15, color: const Color(0xFF92400E)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.inter(
                color: const Color(0xFF92400E),
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 4),
      child: Text(title,
          style: GoogleFonts.poppins(
              fontSize: 18, fontWeight: FontWeight.w800, color: textDark)),
    );
  }

  Widget _buildBusCard(dynamic bus) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: primaryBlue.withOpacity(0.1), shape: BoxShape.circle),
          child: const Icon(Icons.directions_bus_rounded,
              color: primaryBlue, size: 20),
        ),
        title: Text(bus['plateNumber'],
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700, fontSize: 16, color: textDark)),
        subtitle: Text(bus['route']?['name'] ?? "Route N/A",
            style: GoogleFonts.inter(color: textMuted, fontSize: 13)),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _getStatusColor(bus['status']).withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(bus['status'],
              style: GoogleFonts.inter(
                  color: _getStatusColor(bus['status']),
                  fontSize: 11,
                  fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }

  Widget _buildDriverCard(dynamic driver) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leading: CircleAvatar(
            radius: 20,
            backgroundColor: surfaceBlue,
            child:
                const Icon(Icons.person_rounded, color: primaryBlue, size: 20)),
        title: Text(driver['name'],
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700, fontSize: 16, color: textDark)),
        subtitle: Text("NIC: ${driver['nicNumber']}",
            style: GoogleFonts.inter(color: textMuted, fontSize: 13)),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _getStatusColor(driver['status']).withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(driver['status'],
              style: GoogleFonts.inter(
                  color: _getStatusColor(driver['status']),
                  fontSize: 11,
                  fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }

  Widget _buildActionButton(
      String label, IconData icon, VoidCallback onPressed) {
    return Container(
      width: double.infinity,
      height: 52,
      decoration: BoxDecoration(
        gradient: primaryGradient,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: primaryBlue.withOpacity(0.2),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      child: ElevatedButton.icon(
        icon: Icon(icon, size: 20),
        label: Text(label,
            style:
                GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 15)),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 0,
        ),
        onPressed: onPressed,
      ),
    );
  }
}
