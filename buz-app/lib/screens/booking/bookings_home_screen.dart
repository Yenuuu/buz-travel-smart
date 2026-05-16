// Purpose: Builds the Bookings Home screen for the booking area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../constants.dart';
import '../../services/api_service.dart';

class BookingsHomeScreen extends StatefulWidget {
  const BookingsHomeScreen({super.key});

  @override
  State<BookingsHomeScreen> createState() => _BookingsHomeScreenState();
}

class _BookingsHomeScreenState extends State<BookingsHomeScreen> {
  final ApiService _api = ApiService();

  DateTime _selectedDate = DateTime.now();
  String? _selectedToStopId;
  List<dynamic> _allStops = [];
  bool _isLoadingStops = true;

  List<dynamic> _buses = [];
  bool _isSearching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStops();
  }

  Future<void> _loadStops() async {
    try {
      final stops = await _api.get('/api/search/stops');
      if (mounted) {
        setState(() {
          _allStops = stops is List ? stops : [];
          _isLoadingStops = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingStops = false);
    }
  }

  Future<void> _selectDate(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: today,
      lastDate: today.add(const Duration(days: 3)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(primary: primaryBlue),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        _buses = [];
      });
    }
  }

  Future<void> _searchBuses() async {
    if (_selectedToStopId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select a destination')));
      return;
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selectedDay =
        DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
    if (selectedDay.isBefore(today) ||
        selectedDay.isAfter(today.add(const Duration(days: 3)))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Booking date must be from today to 3 days ahead')),
      );
      return;
    }
    setState(() {
      _isSearching = true;
      _error = null;
      _buses = [];
    });

    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);

    try {
      final results = await _api.get(
          '/api/bookings/search?date=$dateStr&toStopId=$_selectedToStopId');
      if (mounted) {
        setState(() {
          _buses = results is List ? results : [];
          _isSearching = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _isSearching = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final formattedDate = DateFormat('EEE, d MMM yyyy').format(_selectedDate);

    return Scaffold(
      backgroundColor: surfaceBlue,
      appBar: AppBar(
        title: Text('Book a Seat',
            style: GoogleFonts.poppins(
                color: textDark, fontWeight: FontWeight.w600)),
        backgroundColor: bgWhite,
        elevation: 0,
        iconTheme: IconThemeData(color: textDark),
        centerTitle: true,
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              color: bgWhite,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Select Journey Details',
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          color: textDark,
                          fontSize: 16)),
                  const SizedBox(height: 16),

                  // Date Picker
                  Text('Travel Date',
                      style: GoogleFonts.inter(
                          fontSize: 13,
                          color: textMuted,
                          fontWeight: FontWeight.w500)),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () => _selectDate(context),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.calendar_today,
                              size: 18, color: primaryBlue),
                          const SizedBox(width: 10),
                          Text(formattedDate,
                              style: GoogleFonts.inter(
                                  fontSize: 15, color: textDark)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Destination Dropdown
                  Text('Destination',
                      style: GoogleFonts.inter(
                          fontSize: 13,
                          color: textMuted,
                          fontWeight: FontWeight.w500)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: _isLoadingStops
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 14),
                            child: SizedBox(
                                height: 20,
                                width: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2)),
                          )
                        : DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              hint: Text('Select destination stop',
                                  style: GoogleFonts.inter(color: textMuted)),
                              value: _selectedToStopId,
                              icon: const Icon(Icons.keyboard_arrow_down,
                                  color: primaryBlue),
                              onChanged: (val) {
                                setState(() {
                                  _selectedToStopId = val;
                                  _buses = []; // clear results on change
                                });
                              },
                              items:
                                  _allStops.map<DropdownMenuItem<String>>((s) {
                                return DropdownMenuItem<String>(
                                  value: s['id'] as String,
                                  child: Text(s['name'] as String,
                                      style:
                                          GoogleFonts.inter(color: textDark)),
                                );
                              }).toList(),
                            ),
                          ),
                  ),
                  const SizedBox(height: 24),

                  // Find Buses Button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _isSearching ? null : _searchBuses,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryBlue,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: _isSearching
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : Text('Find Buses',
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
          if (_error != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error!,
                      style: GoogleFonts.inter(color: sosRed),
                      textAlign: TextAlign.center),
                ),
              ),
            )
          else if (_buses.isEmpty && !_isSearching)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.event_seat_outlined,
                        size: 64, color: textMuted.withValues(alpha: 0.5)),
                    const SizedBox(height: 16),
                    Text('No buses found',
                        style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: textDark)),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _buildBusCard(_buses[index]),
                  childCount: _buses.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBusCard(Map<String, dynamic> bus) {
    final timeSlots = (bus['timeSlots'] as List<dynamic>?) ?? [];

    // Check if slots are in the past
    final now = DateTime.now();
    final isToday = _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: primaryBlue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6)),
                child: Text(bus['routeNumber']?.toString() ?? '',
                    style: GoogleFonts.inter(
                        color: primaryBlue,
                        fontWeight: FontWeight.bold,
                        fontSize: 13)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(bus['plateNumber'] ?? '',
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: textDark)),
              ),
              if (bus['type'] == 'AC')
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(6)),
                  child: Text('❄️ AC',
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          color: const Color(0xFF0369A1),
                          fontWeight: FontWeight.w600)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(bus['routeName'] ?? '',
              style: GoogleFonts.inter(fontSize: 13, color: textMuted)),
          const Divider(height: 24),
          Text('Available Time Slots',
              style: GoogleFonts.inter(
                  fontSize: 13, fontWeight: FontWeight.w600, color: textDark)),
          const SizedBox(height: 12),
          if (timeSlots.isEmpty)
            Text('No time slots available.',
                style: GoogleFonts.inter(fontSize: 13, color: textMuted))
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: timeSlots.map((slot) {
                final slotStr = slot.toString();
                bool isPast = false;

                if (isToday) {
                  try {
                    final parts = slotStr.split(':');
                    if (parts.length >= 2) {
                      final h = int.parse(parts[0]);
                      final m = int.parse(parts[1]);
                      final slotTime =
                          DateTime(now.year, now.month, now.day, h, m);
                      isPast = slotTime.isBefore(now);
                    }
                  } catch (e) {
                    // Ignore
                  }
                }

                return ActionChip(
                  label: Text(slotStr,
                      style: GoogleFonts.inter(
                          color: isPast ? textMuted : Colors.white,
                          fontWeight: FontWeight.w600)),
                  backgroundColor: isPast ? Colors.grey.shade200 : primaryBlue,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: Colors.transparent)),
                  onPressed: isPast
                      ? () {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content:
                                      Text('This time slot is in the past.')));
                        }
                      : () {
                          Navigator.pushNamed(context, '/seat-selection',
                              arguments: {
                                'busId': bus['busId'],
                                'busPlate': bus['plateNumber'],
                                'routeNumber': bus['routeNumber'],
                                'routeName': bus['routeName'],
                                'fromStopId': bus['firstStopId'],
                                'fromStopName': bus['firstStopName'],
                                'toStopId': _selectedToStopId,
                                'toStopName': _allStops.firstWhere(
                                    (s) => s['id'] == _selectedToStopId,
                                    orElse: () => {'name': ''})['name'],
                                'travelDate': _selectedDate.toIso8601String(),
                                'timeSlot': slotStr,
                                'fare':
                                    (bus['fare'] as num?)?.toDouble() ?? 0.0,
                              });
                        },
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}
