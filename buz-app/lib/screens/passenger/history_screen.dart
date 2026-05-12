import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../constants.dart';
import '../../services/api_service.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final ApiService _api = ApiService();
  List<dynamic> _history = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchHistory();
  }

  Future<void> _fetchHistory() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await _api.get('/api/history/mine');
      if (mounted) {
        setState(() {
          _history = data is List ? data : [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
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
        title: Text('Journey History',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.w600, color: textDark)),
        backgroundColor: bgWhite,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: textDark),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: textMuted),
            onPressed: _fetchHistory,
          )
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: primaryBlue))
          : _error != null
              ? _buildError()
              : _history.isEmpty
                  ? _buildEmpty()
                  : RefreshIndicator(
                      onRefresh: _fetchHistory,
                      color: primaryBlue,
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        itemCount: _history.length,
                        itemBuilder: (context, i) =>
                            _buildHistoryCard(_history[i]),
                      ),
                    ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 56, color: sosRed.withOpacity(0.7)),
          const SizedBox(height: 12),
          Text('Could not load history',
              style: GoogleFonts.poppins(
                  fontSize: 16, color: textDark, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(_error ?? '',
              style: GoogleFonts.inter(fontSize: 13, color: textMuted)),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.directions_bus_outlined,
              size: 64, color: textMuted.withOpacity(0.5)),
          const SizedBox(height: 16),
          Text('No journeys yet',
              style: GoogleFonts.poppins(
                  fontSize: 18, fontWeight: FontWeight.w600, color: textDark)),
          const SizedBox(height: 8),
          Text('Your completed bus trips will appear here.',
              style: GoogleFonts.inter(fontSize: 14, color: textMuted),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _buildHistoryCard(Map<String, dynamic> trip) {
    final fromName = trip['fromStop']?['name'] ?? '—';
    final toName = trip['toStop']?['name'] ?? '—';
    final plate = trip['bus']?['plateNumber'] ?? '—';
    final busType = trip['bus']?['type'] ?? '';
    final fare = (trip['fareCharged'] as num?)?.toDouble() ?? 0.0;
    final rating = trip['rating'] as int?;
    final createdAt =
        trip['createdAt'] != null ? DateTime.tryParse(trip['createdAt']) : null;

    final dateLabel = createdAt != null
        ? '${createdAt.day.toString().padLeft(2, '0')}/'
            '${createdAt.month.toString().padLeft(2, '0')}/'
            '${createdAt.year}  '
            '${createdAt.hour.toString().padLeft(2, '0')}:'
            '${createdAt.minute.toString().padLeft(2, '0')}'
        : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: primaryBlue.withOpacity(0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Route row ─────────────────────────────────────────────
            Row(
              children: [
                const Icon(Icons.radio_button_checked,
                    size: 16, color: successGreen),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(fromName,
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: textDark)),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 7),
              child:
                  Container(width: 2, height: 16, color: Colors.grey.shade200),
            ),
            Row(
              children: [
                const Icon(Icons.location_on, size: 16, color: sosRed),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(toName,
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: textDark)),
                ),
              ],
            ),

            const Divider(height: 20),

            // ── Details row ───────────────────────────────────────────
            Row(
              children: [
                Icon(Icons.directions_bus, size: 15, color: textMuted),
                const SizedBox(width: 5),
                Text(plate,
                    style: GoogleFonts.inter(fontSize: 13, color: textMuted)),
                if (busType.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: busType == 'AC'
                          ? const Color(0xFFE0F2FE)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(busType == 'AC' ? '❄️ AC' : 'Non-AC',
                        style:
                            GoogleFonts.inter(fontSize: 11, color: textMuted)),
                  ),
                ],
                const Spacer(),
                Text('LKR ${fare.toStringAsFixed(0)}',
                    style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: successGreen)),
              ],
            ),

            if (dateLabel.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.calendar_today, size: 13, color: textMuted),
                  const SizedBox(width: 5),
                  Text(dateLabel,
                      style: GoogleFonts.inter(fontSize: 12, color: textMuted)),
                ],
              ),
            ],

            // ── Star rating ───────────────────────────────────────────
            if (rating != null) ...[
              const SizedBox(height: 10),
              Row(
                children: List.generate(
                    5,
                    (i) => Icon(
                          i < rating ? Icons.star : Icons.star_border,
                          color: const Color(0xFFF59E0B),
                          size: 18,
                        )),
              ),
            ] else ...[
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () => _showRatingDialog(trip['id']),
                child: Text('Rate this journey ›',
                    style: GoogleFonts.inter(
                        fontSize: 13,
                        color: primaryBlue,
                        fontWeight: FontWeight.w500)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showRatingDialog(String historyId) {
    int tempRating = 0;
    final feedbackCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Rate your journey',
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('How was your experience?',
                  style: GoogleFonts.inter(color: textMuted, fontSize: 13)),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                    5,
                    (i) => GestureDetector(
                          onTap: () => setS(() => tempRating = i + 1),
                          child: Icon(
                            i < tempRating ? Icons.star : Icons.star_border,
                            color: const Color(0xFFF59E0B),
                            size: 36,
                          ),
                        )),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: feedbackCtrl,
                maxLines: 2,
                style: GoogleFonts.inter(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Any feedback? (optional)',
                  hintStyle: GoogleFonts.inter(color: textMuted),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel', style: GoogleFonts.inter(color: textMuted)),
            ),
            ElevatedButton(
              onPressed: tempRating > 0
                  ? () async {
                      Navigator.pop(ctx);
                      try {
                        await _api.patch('/api/history/$historyId/rate', {
                          'rating': tempRating,
                          if (feedbackCtrl.text.trim().isNotEmpty)
                            'feedback': feedbackCtrl.text.trim(),
                        });
                        _fetchHistory();
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text('Could not submit rating: $e')));
                        }
                      }
                    }
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryBlue,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              child:
                  Text('Submit', style: GoogleFonts.inter(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}
