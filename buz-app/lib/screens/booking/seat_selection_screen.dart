// Purpose: Builds the Seat Selection screen for the booking area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../constants.dart';
import '../../services/api_service.dart';

class SeatSelectionScreen extends StatefulWidget {
  const SeatSelectionScreen({super.key});

  @override
  State<SeatSelectionScreen> createState() => _SeatSelectionScreenState();
}

class _SeatSelectionScreenState extends State<SeatSelectionScreen> {
  final ApiService _api = ApiService();

  late Map<String, dynamic> _args;
  bool _isInit = false;

  List<dynamic> _seats = [];
  bool _isLoading = true;
  String? _error;

  final Set<String> _selectedSeats = {};
  static const int _maxTickets = 5;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInit) {
      final args =
          ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      if (args != null) {
        _args = args;
        _isInit = true;
        _fetchSeats();
      }
    }
  }

  Future<void> _fetchSeats() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final String busId = _args['busId'];
      final String date = _args['travelDate'];
      final String timeSlot = _args['timeSlot'];

      final results = await _api
          .get('/api/bookings/seats/$busId?date=$date&timeSlot=$timeSlot');
      if (mounted) {
        setState(() {
          _seats = results is List ? results : [];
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

  void _onSeatTap(String seatNumber, String status) {
    if (status == 'BOOKED') return;

    setState(() {
      if (_selectedSeats.contains(seatNumber)) {
        _selectedSeats.remove(seatNumber);
      } else {
        if (_selectedSeats.length >= _maxTickets) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('You can reserve 1 to 5 tickets only.')),
          );
          return;
        }
        _selectedSeats.add(seatNumber);
      }
    });
  }

  void _proceed() {
    if (_selectedSeats.isEmpty || _selectedSeats.length > _maxTickets) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You can reserve 1 to 5 tickets only.')),
      );
      return;
    }
    Navigator.pushNamed(context, '/payment', arguments: {
      ..._args,
      'seatNumber': _selectedSeats.first,
      'seatNumbers': _selectedSeats.toList()..sort(),
      'ticketCount': _selectedSeats.length,
      'fare': (_args['fare'] as num?)?.toDouble() ?? 0.0,
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInit) return const Scaffold();

    final DateTime parsedDate = DateTime.parse(_args['travelDate']);
    final String dateStr = DateFormat('EEE, d MMM').format(parsedDate);
    final String timeSlot = _args['timeSlot'];
    final String fromStop = _args['fromStopName'] ?? 'Start';

    return Scaffold(
      backgroundColor: surfaceBlue,
      appBar: AppBar(
        title: Text('Select a Seat',
            style: GoogleFonts.poppins(
                color: textDark, fontWeight: FontWeight.w600)),
        backgroundColor: bgWhite,
        elevation: 0,
        iconTheme: IconThemeData(color: textDark),
        centerTitle: true,
      ),
      body: Column(
        children: [
          // Info Card
          Container(
            color: bgWhite,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: primaryBlue.withValues(alpha: 0.1),
                      shape: BoxShape.circle),
                  child: const Icon(Icons.directions_bus, color: primaryBlue),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(_args['plateNumber'] ?? _args['busPlate'] ?? '',
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: textDark)),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                                color: primaryBlue,
                                borderRadius: BorderRadius.circular(4)),
                            child: Text(_args['routeNumber']?.toString() ?? '',
                                style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold)),
                          )
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('$dateStr • $timeSlot',
                          style: GoogleFonts.inter(
                              fontSize: 13, color: textMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Disclaimer
          Container(
            width: double.infinity,
            color: const Color(0xFFFEF3C7),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
            child: Row(
              children: [
                const Icon(Icons.info_outline,
                    color: Color(0xFFD97706), size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Note: Booking is valid from $fromStop only.',
                      style: GoogleFonts.inter(
                          color: const Color(0xFF92400E),
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                )
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Legend
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildLegendItem(
                    Colors.green.shade100, Colors.green.shade700, 'Available'),
                _buildLegendItem(primaryBlue, Colors.white, 'Selected'),
                _buildLegendItem(
                    Colors.grey.shade300, Colors.grey.shade600, 'Booked'),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Seat Grid
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: primaryBlue))
                : _error != null
                    ? Center(
                        child: Text(_error!,
                            style: GoogleFonts.inter(color: sosRed)))
                    : _seats.isEmpty
                        ? Center(
                            child: Text('Wheel layout not available',
                                style: GoogleFonts.inter(color: textMuted)))
                        : GridView.builder(
                            padding: const EdgeInsets.all(24),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 4,
                              childAspectRatio: 1.0,
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 16,
                            ),
                            itemCount: _seats.length,
                            itemBuilder: (context, index) {
                              final seat = _seats[index];
                              final String seatNumber = seat['seatNumber'];
                              final String status = seat['status'];
                              final bool isSelected =
                                  _selectedSeats.contains(seatNumber);
                              final bool isBooked = status == 'BOOKED';

                              return GestureDetector(
                                onTap: () => _onSeatTap(seatNumber, status),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? primaryBlue
                                        : (isBooked
                                            ? Colors.grey.shade300
                                            : Colors.green.shade50),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSelected
                                          ? primaryBlue
                                          : (isBooked
                                              ? Colors.grey.shade400
                                              : Colors.green.shade400),
                                      width: isSelected ? 2 : 1,
                                    ),
                                    boxShadow: isSelected
                                        ? [
                                            BoxShadow(
                                                color: primaryBlue.withValues(
                                                    alpha: 0.3),
                                                blurRadius: 8,
                                                offset: const Offset(0, 4))
                                          ]
                                        : [],
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    seatNumber,
                                    style: GoogleFonts.inter(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: isSelected
                                          ? Colors.white
                                          : (isBooked
                                              ? Colors.grey.shade600
                                              : Colors.green.shade700),
                                      decoration: isBooked
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
          ),

          // Bottom Bar
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: bgWhite,
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, -4))
              ],
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _selectedSeats.isEmpty ? null : _proceed,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    disabledBackgroundColor: Colors.grey.shade200,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: Text(
                      _selectedSeats.isEmpty
                          ? 'Select 1 to 5 Seats'
                          : 'Confirm ${_selectedSeats.length} Seat${_selectedSeats.length == 1 ? '' : 's'}',
                      style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: _selectedSeats.isEmpty
                              ? Colors.grey
                              : Colors.white)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(Color bgColor, Color textColor, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
              color: bgColor, borderRadius: BorderRadius.circular(4)),
        ),
        const SizedBox(width: 6),
        Text(label, style: GoogleFonts.inter(fontSize: 13, color: textMuted)),
      ],
    );
  }
}
