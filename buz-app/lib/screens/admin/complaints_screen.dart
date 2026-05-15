// Purpose: Builds the Complaints screen for the admin area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../constants.dart';
import '../../services/api_service.dart';
import '../../widgets/portal_app_bar.dart';

class ComplaintsScreen extends StatefulWidget {
  const ComplaintsScreen({super.key});

  @override
  State<ComplaintsScreen> createState() => _ComplaintsScreenState();
}

class _ComplaintsScreenState extends State<ComplaintsScreen> {
  final ApiService _api = ApiService();
  List<dynamic> _complaints = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchComplaints();
  }

  Future<void> _fetchComplaints() async {
    setState(() => _isLoading = true);
    try {
      final res = await _api.get('/api/safety/complaints-all');
      if (mounted)
        setState(() {
          _complaints = res;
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
      appBar: PortalAppBar(title: 'Complaints'),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _complaints.isEmpty
              ? _buildEmptyState()
              : RefreshIndicator(
                  onRefresh: _fetchComplaints,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _complaints.length,
                    itemBuilder: (ctx, i) =>
                        _buildComplaintCard(_complaints[i]),
                  ),
                ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.thumb_up_alt_outlined,
              size: 64, color: textMuted.withOpacity(0.5)),
          const SizedBox(height: 16),
          Text('No complaints found',
              style: GoogleFonts.inter(
                  color: textMuted, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildComplaintCard(dynamic complaint) {
    final bus = complaint['boardingSession']?['tripSession']?['bus'];
    final route = bus?['route'];
    final date =
        DateTime.tryParse(complaint['createdAt'] ?? '') ?? DateTime.now();
    final formattedDate = DateFormat('MMM d, h:mm a').format(date);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: bgWhite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.red.withOpacity(0.1))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(bus?['plateNumber'] ?? 'Unknown',
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: primaryBlue)),
              Text(formattedDate,
                  style: GoogleFonts.inter(fontSize: 12, color: textMuted)),
            ],
          ),
          const SizedBox(height: 4),
          Text('Route: ${route?['name'] ?? 'Unknown'}',
              style: GoogleFonts.inter(fontSize: 12, color: textMuted)),
          const Divider(height: 24),
          Text(complaint['description'],
              style: GoogleFonts.inter(
                  fontSize: 14, color: textDark, height: 1.5)),
        ],
      ),
    );
  }
}
