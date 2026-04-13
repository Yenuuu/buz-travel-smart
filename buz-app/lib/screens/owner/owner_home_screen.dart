import 'package:flutter/material.dart';
import '../../constants.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';

class OwnerHomeScreen extends StatefulWidget {
  const OwnerHomeScreen({super.key});

  @override
  State<OwnerHomeScreen> createState() => _OwnerHomeScreenState();
}

class _OwnerHomeScreenState extends State<OwnerHomeScreen> {
  final ApiService _apiService = ApiService();
  final AuthService _auth = AuthService();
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
        setState(() => _isLoading = false);
      }
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'APPROVED': return successGreen;
      case 'REJECTED': return sosRed;
      default: return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      backgroundColor: surfaceBlue,
      appBar: AppBar(
        title: const Text("My Dashboard", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: primaryBlue,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.white),
            onPressed: () async {
               await _auth.logout();
               if (mounted) Navigator.pushReplacementNamed(context, '/login');
            },
          ),
        ],
      ),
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
               Navigator.pushNamed(context, '/register-bus').then((_) => _fetchData());
            }),
            const SizedBox(height: 12),
            _buildActionButton("Register New Driver", Icons.person_add, () {
               Navigator.pushNamed(context, '/register-driver').then((_) => _fetchData());
            }),
            
            const SizedBox(height: 48),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.amber.shade100,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.amber.shade300)
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.amber),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      "For any modifications to approved records, please contact BuZ administration.",
                      style: TextStyle(color: Color(0xFF92400E), fontSize: 13),
                    ),
                  )
                ],
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: textDark));
  }

  Widget _buildBusCard(dynamic bus) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: const Icon(Icons.directions_bus, color: primaryBlue),
        title: Text(bus['plateNumber'], style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(bus['route']?['name'] ?? "Route N/A"),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _getStatusColor(bus['status']).withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _getStatusColor(bus['status']))
          ),
          child: Text(
            bus['status'], 
            style: TextStyle(color: _getStatusColor(bus['status']), fontSize: 12, fontWeight: FontWeight.bold)
          ),
        ),
      ),
    );
  }

  Widget _buildDriverCard(dynamic driver) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: const CircleAvatar(backgroundColor: surfaceBlue, child: Icon(Icons.person, color: textMuted)),
        title: Text(driver['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text("NIC: ${driver['nicNumber']}"),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _getStatusColor(driver['status']).withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _getStatusColor(driver['status']))
          ),
          child: Text(
            driver['status'], 
            style: TextStyle(color: _getStatusColor(driver['status']), fontSize: 12, fontWeight: FontWeight.bold)
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton(String label, IconData icon, VoidCallback onPressed) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        icon: Icon(icon),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryBlue,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 0,
        ),
        onPressed: onPressed,
      ),
    );
  }
}
