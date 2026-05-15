// Purpose: Builds the Approvals screen for the admin area of the Flutter app.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../constants.dart';
import '../../services/api_service.dart';
import '../../widgets/portal_app_bar.dart';

class ApprovalsScreen extends StatefulWidget {
  const ApprovalsScreen({super.key});

  @override
  State<ApprovalsScreen> createState() => _ApprovalsScreenState();
}

class _ApprovalsScreenState extends State<ApprovalsScreen> {
  final ApiService _api = ApiService();

  List<dynamic> _pendingBuses = [];
  List<dynamic> _pendingDrivers = [];
  bool _isLoadingBuses = true;
  bool _isLoadingDrivers = true;

  @override
  void initState() {
    super.initState();
    _fetchBuses();
    _fetchDrivers();
  }

  Future<void> _fetchBuses() async {
    setState(() => _isLoadingBuses = true);
    try {
      final res = await _api.get('/api/admin/pending-buses');
      if (mounted)
        setState(() {
          _pendingBuses = res;
          _isLoadingBuses = false;
        });
    } catch (e) {
      if (mounted) setState(() => _isLoadingBuses = false);
    }
  }

  Future<void> _fetchDrivers() async {
    setState(() => _isLoadingDrivers = true);
    try {
      final res = await _api.get('/api/admin/pending-drivers');
      if (mounted)
        setState(() {
          _pendingDrivers = res;
          _isLoadingDrivers = false;
        });
    } catch (e) {
      if (mounted) setState(() => _isLoadingDrivers = false);
    }
  }

  Future<void> _handleAction(String type, String id, bool approve) async {
    final action = approve ? 'approve' : 'reject';
    final resource = type == 'bus' ? 'buses' : 'drivers';
    final path = '/api/admin/$resource/$id/$action';

    try {
      await _api.patch(path, {});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                '${type == 'bus' ? 'Bus' : 'Driver'} ${approve ? 'Approved' : 'Rejected'}')));
        if (type == 'bus') {
          _fetchBuses();
        } else {
          _fetchDrivers();
        }
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Action failed: $e')));
    }
  }

  void _showDriverDetails(dynamic driver) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Driver Documents',
                style: GoogleFonts.poppins(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            Text('NIC: ${driver['nicNumber']}',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
            const SizedBox(height: 16),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: MediaQuery.of(context).size.width > 700 ? 4 : 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.95,
              children: [
                _buildDocPreview('NIC Front', driver['nicImageUrl']),
                _buildDocPreview('NIC Back', driver['nicBackImageUrl']),
                _buildDocPreview('License Front', driver['licenseImageUrl']),
                _buildDocPreview('License Back', driver['licenseBackImageUrl']),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Uint8List? _dataUrlBytes(String source) {
    final comma = source.indexOf(',');
    if (!source.startsWith('data:image') || comma == -1) return null;
    try {
      return base64Decode(source.substring(comma + 1));
    } catch (_) {
      return null;
    }
  }

  Widget _buildDocImage(String source) {
    final bytes = _dataUrlBytes(source);
    if (bytes != null) {
      return Image.memory(bytes, fit: BoxFit.cover);
    }
    return Image.network(source,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Center(child: Icon(Icons.broken_image, color: Colors.grey)));
  }

  Widget _buildDocPreview(String label, String? url) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: GoogleFonts.inter(fontSize: 12, color: textMuted)),
        const SizedBox(height: 8),
        Container(
          height: 120,
          decoration: BoxDecoration(
            color: surfaceBlue,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: url != null && url.isNotEmpty
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: _buildDocImage(url),
                )
              : const Center(
                  child: Icon(Icons.description, color: Colors.grey)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: surfaceBlue,
        appBar: PortalAppBar(
          title: 'Approvals',
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white.withOpacity(0.7),
            indicatorColor: Colors.white,
            labelStyle: GoogleFonts.inter(fontWeight: FontWeight.bold),
            tabs: const [Tab(text: 'Buses'), Tab(text: 'Drivers')],
          ),
        ),
        body: TabBarView(
          children: [
            _buildBusTab(),
            _buildDriverTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildBusTab() {
    if (_isLoadingBuses)
      return const Center(child: CircularProgressIndicator());
    if (_pendingBuses.isEmpty) return _buildEmptyState('No pending buses');

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _pendingBuses.length,
      itemBuilder: (ctx, i) => _buildBusCard(_pendingBuses[i]),
    );
  }

  Widget _buildDriverTab() {
    if (_isLoadingDrivers)
      return const Center(child: CircularProgressIndicator());
    if (_pendingDrivers.isEmpty) return _buildEmptyState('No pending drivers');

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _pendingDrivers.length,
      itemBuilder: (ctx, i) => _buildDriverCard(_pendingDrivers[i]),
    );
  }

  Widget _buildEmptyState(String msg) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.inbox_outlined,
              size: 64, color: textMuted.withOpacity(0.5)),
          const SizedBox(height: 16),
          Text(msg,
              style: GoogleFonts.inter(
                  color: textMuted, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildBusCard(dynamic bus) {
    final ownerName = bus['busOwner']?['name'] ?? 'Unknown Owner';
    final routeName = bus['route']?['name'] ?? 'Unknown Route';
    final isAC = bus['type'] == 'AC';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: bgWhite, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(bus['plateNumber'],
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold, fontSize: 16)),
              const Spacer(),
              _buildTypeChip(isAC),
            ],
          ),
          const SizedBox(height: 8),
          _buildInfoRow(Icons.person, 'Owner: $ownerName'),
          _buildInfoRow(Icons.alt_route, 'Route: $routeName'),
          const Divider(height: 24),
          Row(
            children: [
              Expanded(
                  child: _buildActionButton('REJECT', sosRed,
                      () => _handleAction('bus', bus['id'], false))),
              const SizedBox(width: 12),
              Expanded(
                  child: _buildActionButton('APPROVE', successGreen,
                      () => _handleAction('bus', bus['id'], true))),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildDriverCard(dynamic driver) {
    final ownerName = driver['busOwner']?['name'] ?? 'Unknown Owner';

    return GestureDetector(
      onTap: () => _showDriverDetails(driver),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: bgWhite, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(driver['name'],
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 4),
            Text('NIC: ${driver['nicNumber']}',
                style: GoogleFonts.inter(color: textMuted, fontSize: 13)),
            const SizedBox(height: 8),
            _buildInfoRow(Icons.business_center, 'Owned by: $ownerName'),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                    child: _buildActionButton('REJECT', sosRed,
                        () => _handleAction('driver', driver['id'], false))),
                const SizedBox(width: 12),
                Expanded(
                    child: _buildActionButton('APPROVE', successGreen,
                        () => _handleAction('driver', driver['id'], true))),
              ],
            )
          ],
        ),
      ),
    );
  }

  Widget _buildTypeChip(bool isAC) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
          color: isAC ? const Color(0xFFE0F2FE) : surfaceBlue,
          borderRadius: BorderRadius.circular(6)),
      child: Text(isAC ? '❄️ AC' : 'Non-AC',
          style: GoogleFonts.inter(
              fontSize: 11,
              color: isAC ? Colors.blue : textMuted,
              fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildInfoRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(icon, size: 14, color: textMuted),
          const SizedBox(width: 6),
          Expanded(
              child: Text(text,
                  style: GoogleFonts.inter(fontSize: 13, color: textDark))),
        ],
      ),
    );
  }

  Widget _buildActionButton(String label, Color color, VoidCallback onTap) {
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
          backgroundColor: color,
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
      child: Text(label,
          style: GoogleFonts.inter(
              color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
    );
  }
}
