import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../constants.dart';
import '../../services/api_service.dart';

class MyBookingsScreen extends StatefulWidget {
  const MyBookingsScreen({super.key});

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends State<MyBookingsScreen> {
  final ApiService _api = ApiService();

  List<dynamic> _upcoming = [];
  List<dynamic> _past = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchBookings();
  }

  Future<void> _fetchBookings() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await _api.get('/api/bookings/my-bookings');
      if (mounted) {
        final now = DateTime.now();
        final startOfToday = DateTime(now.year, now.month, now.day);

        final List<dynamic> bookings =
            results is List ? _groupBookings(results) : [];
        final upcoming = [];
        final past = [];

        for (var b in bookings) {
          final tDate = DateTime.tryParse(b['travelDate'] ?? '');
          if (tDate != null && !tDate.isBefore(startOfToday)) {
            upcoming.add(b);
          } else {
            past.add(b);
          }
        }

        setState(() {
          _upcoming = upcoming;
          _past = past;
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

  Future<void> _addBooking() async {
    await Navigator.pushNamed(context, '/bookings-home');
    if (mounted) {
      _fetchBookings();
    }
  }

  List<Map<String, dynamic>> _groupBookings(List<dynamic> bookings) {
    final grouped = <String, Map<String, dynamic>>{};

    for (final item in bookings) {
      if (item is! Map) continue;
      final booking = Map<String, dynamic>.from(item);
      final key = _bookingGroupKey(booking);
      final seatNumber = booking['seatNumber']?.toString();

      final existing = grouped[key];
      if (existing == null) {
        grouped[key] = {
          ...booking,
          'bookingIds': [booking['id']],
          'seatNumbers': [
            if (seatNumber != null && seatNumber.trim().isNotEmpty) seatNumber,
          ],
          'ticketCount': 1,
        };
        continue;
      }

      final bookingIds = existing['bookingIds'];
      if (bookingIds is List) {
        bookingIds.add(booking['id']);
      }

      final seatNumbers = existing['seatNumbers'];
      if (seatNumbers is List) {
        if (seatNumber != null &&
            seatNumber.trim().isNotEmpty &&
            !seatNumbers.contains(seatNumber)) {
          seatNumbers.add(seatNumber);
          seatNumbers.sort(_compareSeatNumbers);
        }
        existing['ticketCount'] = seatNumbers.length;
      } else {
        existing['ticketCount'] = (existing['ticketCount'] as int? ?? 1) + 1;
      }
    }

    final values = grouped.values.toList();
    values.sort((a, b) {
      final aDate = DateTime.tryParse(a['travelDate']?.toString() ?? '');
      final bDate = DateTime.tryParse(b['travelDate']?.toString() ?? '');
      if (aDate == null && bDate == null) return 0;
      if (aDate == null) return 1;
      if (bDate == null) return -1;
      return bDate.compareTo(aDate);
    });
    return values;
  }

  String _bookingGroupKey(Map<String, dynamic> booking) {
    final groupId = booking['bookingGroupId']?.toString().trim();
    if (groupId != null && groupId.isNotEmpty) {
      return 'group:$groupId';
    }

    final createdAt = DateTime.tryParse(booking['createdAt']?.toString() ?? '');
    final createdBucket = createdAt == null
        ? booking['id']?.toString() ?? ''
        : DateTime(
            createdAt.year,
            createdAt.month,
            createdAt.day,
            createdAt.hour,
            createdAt.minute,
            (createdAt.second ~/ 10) * 10,
          ).toIso8601String();

    return [
      'legacy',
      booking['busId']?.toString() ?? booking['bus']?['id']?.toString() ?? '',
      booking['travelDate']?.toString() ?? '',
      booking['timeSlot']?.toString() ?? '',
      booking['fromStopId']?.toString() ?? '',
      booking['toStopId']?.toString() ?? '',
      createdBucket,
    ].join('|');
  }

  int _compareSeatNumbers(dynamic a, dynamic b) {
    final left = a.toString();
    final right = b.toString();
    final leftMatch = RegExp(r'^(\d+)(.*)$').firstMatch(left);
    final rightMatch = RegExp(r'^(\d+)(.*)$').firstMatch(right);

    if (leftMatch != null && rightMatch != null) {
      final leftNumber = int.tryParse(leftMatch.group(1) ?? '') ?? 0;
      final rightNumber = int.tryParse(rightMatch.group(1) ?? '') ?? 0;
      if (leftNumber != rightNumber) return leftNumber.compareTo(rightNumber);
      return (leftMatch.group(2) ?? '').compareTo(rightMatch.group(2) ?? '');
    }

    return left.compareTo(right);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: bgSurface,
        appBar: AppBar(
          backgroundColor: bgWhite,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          leading: Navigator.canPop(context)
              ? GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: surfaceBlue,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.arrow_back_ios_new_rounded,
                        color: textDark, size: 18),
                  ),
                )
              : null,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset('assets/images/buz_logo.png', width: 28, height: 28),
              const SizedBox(width: 8),
              Text('My Bookings',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    color: textDark,
                    fontSize: 17,
                  )),
            ],
          ),
          actions: [
            GestureDetector(
              onTap: _addBooking,
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                height: 36,
                decoration: BoxDecoration(
                  color: primaryBlue,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.add_rounded,
                        color: Colors.white, size: 18),
                    const SizedBox(width: 4),
                    Text(
                      'Add',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            GestureDetector(
              onTap: _fetchBookings,
              child: Container(
                margin: const EdgeInsets.only(right: 12),
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: surfaceBlue,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.refresh_rounded,
                    color: primaryBlue, size: 20),
              ),
            ),
          ],
          bottom: TabBar(
            labelColor: primaryBlue,
            unselectedLabelColor: textMuted,
            indicatorColor: primaryBlue,
            indicatorWeight: 2.5,
            labelStyle:
                GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 14),
            unselectedLabelStyle:
                GoogleFonts.inter(fontWeight: FontWeight.w500, fontSize: 14),
            tabs: const [
              Tab(text: 'Upcoming'),
              Tab(text: 'Past'),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator(color: primaryBlue))
            : _error != null
                ? Center(
                    child:
                        Text(_error!, style: GoogleFonts.inter(color: sosRed)))
                : TabBarView(
                    children: [
                      _buildList(_upcoming, isUpcoming: true),
                      _buildList(_past, isUpcoming: false),
                    ],
                  ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _addBooking,
          backgroundColor: primaryBlue,
          icon: const Icon(Icons.add_rounded, color: Colors.white),
          label: Text(
            'Add',
            style: GoogleFonts.inter(
                color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }

  Widget _buildList(List<dynamic> list, {required bool isUpcoming}) {
    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long_outlined,
                size: 64, color: textMuted.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text(isUpcoming ? 'No upcoming bookings' : 'No past bookings found',
                style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: textDark)),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchBookings,
      color: primaryBlue,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: list.length,
        itemBuilder: (context, i) => _buildBookingCard(list[i], isUpcoming),
      ),
    );
  }

  Widget _buildBookingCard(dynamic booking, bool isUpcoming) {
    final tDate = DateTime.tryParse(booking['travelDate'] ?? '');
    final dateStr = tDate != null
        ? DateFormat('EEE, d MMM yyyy').format(tDate)
        : 'Unknown Date';
    final seatNumbers = (booking['seatNumbers'] is List
            ? booking['seatNumbers'] as List
            : [booking['seatNumber']])
        .where((seat) => seat != null && seat.toString().trim().isNotEmpty)
        .map((seat) => seat.toString())
        .toList()
      ..sort(_compareSeatNumbers);
    final ticketCount =
        int.tryParse(booking['ticketCount']?.toString() ?? '') ??
            seatNumbers.length;
    final seatsText = seatNumbers.isEmpty ? '-' : seatNumbers.join(', ');
    final fromStopName = booking['fromStop']?['name']?.toString() ?? 'Unknown';
    final toStopName = booking['toStop']?['name']?.toString() ?? 'Unknown';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: primaryBlue.withValues(alpha: 0.07),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(booking['bus']?['plateNumber'] ?? 'Unknown Bus',
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: isUpcoming ? textDark : textMuted)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isUpcoming
                      ? successGreen.withValues(alpha: 0.1)
                      : Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(isUpcoming ? 'CONFIRMED' : 'COMPLETED',
                    style: GoogleFonts.inter(
                        color: isUpcoming ? successGreen : textMuted,
                        fontWeight: FontWeight.bold,
                        fontSize: 11)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Route: ${booking['bus']?['route']?['name'] ?? ''}',
              style: GoogleFonts.inter(fontSize: 13, color: textMuted)),
          const Divider(height: 24),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Date',
                        style:
                            GoogleFonts.inter(fontSize: 12, color: textMuted)),
                    const SizedBox(height: 2),
                    Text(dateStr,
                        style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isUpcoming ? textDark : textMuted)),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Time',
                        style:
                            GoogleFonts.inter(fontSize: 12, color: textMuted)),
                    const SizedBox(height: 2),
                    Text(booking['timeSlot'] ?? '',
                        style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isUpcoming ? textDark : textMuted)),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tickets',
                        style:
                            GoogleFonts.inter(fontSize: 12, color: textMuted)),
                    const SizedBox(height: 2),
                    Text('$ticketCount',
                        style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: primaryBlue)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: surfaceBlue.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(12),
            ),
            child: RichText(
              text: TextSpan(
                style: GoogleFonts.inter(fontSize: 13, color: textMuted),
                children: [
                  TextSpan(
                    text: ticketCount == 1 ? 'Seat: ' : 'Seats: ',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(
                    text: seatsText,
                    style: TextStyle(
                      color: isUpcoming ? textDark : textMuted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                  child: Text(fromStopName,
                      style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: isUpcoming ? textDark : textMuted))),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8.0),
                child: Icon(Icons.arrow_forward_rounded,
                    size: 14, color: Colors.grey),
              ),
              Expanded(
                  child: Text(toStopName,
                      style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: isUpcoming ? textDark : textMuted),
                      textAlign: TextAlign.right)),
            ],
          ),
        ],
      ),
    );
  }
}
