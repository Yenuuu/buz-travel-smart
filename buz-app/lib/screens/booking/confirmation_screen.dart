// Purpose: Builds the Confirmation screen for the booking area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../constants.dart';

class ConfirmationScreen extends StatefulWidget {
  const ConfirmationScreen({super.key});

  @override
  State<ConfirmationScreen> createState() => _ConfirmationScreenState();
}

class _ConfirmationScreenState extends State<ConfirmationScreen>
    with SingleTickerProviderStateMixin {
  late Map<String, dynamic> _args;
  bool _isInit = false;

  late AnimationController _animController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _scaleAnimation =
        CurvedAnimation(parent: _animController, curve: Curves.elasticOut);
    _animController.forward();
  }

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

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _viewMyBookings() {
    Navigator.pushNamedAndRemoveUntil(
        context, '/my-bookings', ModalRoute.withName('/passenger-home'));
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
    final ticketCount =
        int.tryParse(_args['ticketCount']?.toString() ?? '') ?? seats.length;

    return Scaffold(
      backgroundColor: bgWhite,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(),

              ScaleTransition(
                scale: _scaleAnimation,
                child: Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    color: successGreen.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check_circle,
                      color: successGreen, size: 56),
                ),
              ),
              const SizedBox(height: 24),

              Text('Booking Confirmed! ✓',
                  style: GoogleFonts.poppins(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: textDark)),
              const SizedBox(height: 8),

              Text('Reference: ${_args['confirmationNumber']}',
                  style: GoogleFonts.inter(
                      fontSize: 16,
                      color: primaryBlue,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1)),

              const SizedBox(height: 48),

              // Summary Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: surfaceBlue,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTextRow('Bus', _args['busPlate']),
                    const SizedBox(height: 12),
                    _buildTextRow('Date', dateStr),
                    const SizedBox(height: 12),
                    _buildTextRow('Time', _args['timeSlot']),
                    const SizedBox(height: 12),
                    _buildTextRow('Tickets', ticketCount.toString(),
                        color: primaryBlue),
                    const SizedBox(height: 12),
                    _buildTextRow('Seats', seats.join(', '),
                        color: primaryBlue),
                    const Divider(height: 24, color: Colors.white),
                    _buildTextRow('From', _args['fromStopName']),
                    const SizedBox(height: 6),
                    _buildTextRow('To', _args['toStopName']),
                  ],
                ),
              ),

              const Spacer(),

              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _viewMyBookings,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: Text('View My Bookings',
                      style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextRow(String label, dynamic value, {Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: GoogleFonts.inter(color: textMuted, fontSize: 14)),
        Flexible(
          child: Text(
            value.toString(),
            textAlign: TextAlign.right,
            style: GoogleFonts.inter(
                color: color ?? textDark,
                fontWeight: FontWeight.bold,
                fontSize: 14),
          ),
        ),
      ],
    );
  }
}
