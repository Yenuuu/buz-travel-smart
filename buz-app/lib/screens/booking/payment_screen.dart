// Purpose: Builds the Payment screen for the booking area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../constants.dart';
import '../../services/api_service.dart';

class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  final ApiService _api = ApiService();
  bool _isPaying = false;
  late Map<String, dynamic> _args;
  bool _isInit = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInit) {
      final args =
          ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      if (args != null) {
        _args = args;
        _isInit = true;
      }
    }
  }

  Future<void> _processPayment() async {
    setState(() => _isPaying = true);

    try {
      final seatNumbers =
          (_args['seatNumbers'] as List? ?? [_args['seatNumber']])
              .map((seat) => seat.toString())
              .where((seat) => seat.isNotEmpty)
              .toList();
      if (seatNumbers.isEmpty || seatNumbers.length > 5) {
        throw Exception('You can reserve 1 to 5 tickets only.');
      }

      // 1. Reserve Seat
      final reserveRes = await _api.post('/api/bookings/reserve', {
        'busId': _args['busId'],
        'seatNumbers': seatNumbers,
        'ticketCount': seatNumbers.length,
        'travelDate': _args['travelDate'],
        'timeSlot': _args['timeSlot'],
        'fromStopId': _args['fromStopId'],
        'toStopId': _args['toStopId'],
      });

      final bookingIds =
          (reserveRes['bookingIds'] as List? ?? [reserveRes['bookingId']])
              .map((id) => id.toString())
              .where((id) => id.isNotEmpty)
              .toList();

      // 2. Pay
      final confirmations = <String>[];
      for (final bookingId in bookingIds) {
        final payRes = await _api.post('/api/bookings/pay/$bookingId', {});
        confirmations.add(payRes['confirmationNumber']?.toString() ?? '');
      }

      if (mounted) {
        // Navigate to confirmation
        Navigator.pushReplacementNamed(context, '/confirmation', arguments: {
          ..._args,
          'seatNumbers': seatNumbers,
          'ticketCount': seatNumbers.length,
          'confirmationNumber':
              confirmations.where((item) => item.isNotEmpty).join(', '),
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isPaying = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  'Payment failed: ${e.toString().replaceFirst('Exception: ', '')}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInit) return const Scaffold();

    final DateTime parsedDate = DateTime.parse(_args['travelDate']);
    final String dateStr = DateFormat('EEE, d MMM yyyy').format(parsedDate);
    final seats = (_args['seatNumbers'] as List? ?? [_args['seatNumber']])
        .map((seat) => seat.toString())
        .where((seat) => seat.isNotEmpty)
        .toList();
    final ticketCount = seats.length;
    final fare = (_args['fare'] as num?)?.toDouble() ?? 0.0;
    final totalFare = fare * ticketCount;

    return Scaffold(
      backgroundColor: surfaceBlue,
      appBar: AppBar(
        title: Text('Booking Summary',
            style: GoogleFonts.poppins(
                color: textDark, fontWeight: FontWeight.w600)),
        backgroundColor: bgWhite,
        elevation: 0,
        iconTheme: IconThemeData(color: textDark),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: bgWhite,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 16,
                        offset: const Offset(0, 4))
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Bus: ${_args['busPlate']}',
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: textDark)),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                              color: primaryBlue.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6)),
                          child: Text('Route ${_args['routeNumber']}',
                              style: GoogleFonts.inter(
                                  color: primaryBlue,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12)),
                        ),
                      ],
                    ),
                    const Divider(height: 32),
                    _buildSummaryRow(Icons.calendar_today, 'Date', dateStr),
                    const SizedBox(height: 16),
                    _buildSummaryRow(
                        Icons.access_time, 'Time', _args['timeSlot']),
                    const SizedBox(height: 16),
                    _buildSummaryRow(Icons.confirmation_number_outlined,
                        'Tickets', ticketCount.toString(),
                        valueColor: primaryBlue),
                    const SizedBox(height: 16),
                    _buildSummaryRow(
                        Icons.event_seat, 'Seats selected', seats.join(', '),
                        valueColor: primaryBlue),
                    const Divider(height: 32),
                    Row(
                      children: [
                        const Icon(Icons.my_location,
                            size: 16, color: primaryBlue),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(_args['fromStopName'] ?? '',
                                style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w500,
                                    color: textDark))),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                        margin: const EdgeInsets.only(left: 7),
                        height: 16,
                        width: 2,
                        color: Colors.grey.shade300),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.location_on, size: 16, color: sosRed),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(_args['toStopName'] ?? '',
                                style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w500,
                                    color: textDark))),
                      ],
                    ),
                    const Divider(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Total Fare',
                            style: GoogleFonts.inter(
                                fontSize: 16, color: textMuted)),
                        Text('LKR ${totalFare.toStringAsFixed(0)}',
                            style: GoogleFonts.poppins(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: successGreen)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Disclaimer
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: Color(0xFFD97706), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                          '⚠ This booking is only valid if you board from ${_args['fromStopName']}. E-tickets are verified upon boarding.',
                          style: GoogleFonts.inter(
                              color: const Color(0xFF92400E),
                              fontSize: 13,
                              height: 1.4)),
                    )
                  ],
                ),
              ),

              const Spacer(),

              // PAY Button
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _isPaying ? null : _processPayment,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                  child: _isPaying
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : Text('PAY NOW',
                          style: GoogleFonts.inter(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                              letterSpacing: 1)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryRow(IconData icon, String label, String value,
      {Color? valueColor}) {
    return Row(
      children: [
        Icon(icon, size: 16, color: textMuted),
        const SizedBox(width: 8),
        Text(label, style: GoogleFonts.inter(color: textMuted, fontSize: 14)),
        const Spacer(),
        Text(value,
            style: GoogleFonts.inter(
                color: valueColor ?? textDark,
                fontWeight: FontWeight.bold,
                fontSize: 14)),
      ],
    );
  }
}
