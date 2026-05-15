// Purpose: Builds the Register Bus screen for the owner area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../constants.dart';
import '../../services/api_service.dart';
import '../../widgets/portal_app_bar.dart';

class RegisterBusScreen extends StatefulWidget {
  const RegisterBusScreen({super.key});

  @override
  State<RegisterBusScreen> createState() => _RegisterBusScreenState();
}

class _RegisterBusScreenState extends State<RegisterBusScreen> {
  final ApiService _apiService = ApiService();
  final _plateController = TextEditingController();

  String _busType = 'AC';
  String? _selectedRouteId;
  List _routes = [];
  bool _seatBookingEnabled = false;
  List<List<String>> _seatPlan =
      List.generate(10, (r) => List.generate(4, (c) => ""));
  List<String> _selectedTimeSlots = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadRoutes();
  }

  Future<void> _loadRoutes() async {
    try {
      final routes = await _apiService.get('/api/owner/routes');
      setState(() => _routes = routes);
    } catch (e) {
      debugPrint("Route load error: $e");
    }
  }

  void _toggleTimeSlot(String slot) {
    setState(() {
      if (_selectedTimeSlots.contains(slot)) {
        _selectedTimeSlots.remove(slot);
      } else {
        _selectedTimeSlots.add(slot);
      }
    });
  }

  Future<void> _submit() async {
    if (_plateController.text.isEmpty || _selectedRouteId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Please fill plate number and select a route")));
      return;
    }

    setState(() => _isLoading = true);

    try {
      final body = {
        'plateNumber': _plateController.text,
        'type': _busType,
        'routeId': _selectedRouteId,
        'seatBookingEnabled': _seatBookingEnabled,
        'timeSlots': _selectedTimeSlots,
      };

      if (_seatBookingEnabled) {
        body['seatPlanJson'] = _seatPlan;
      }

      await _apiService.post('/api/owner/register-bus', body);

      if (!mounted) return;

      showModalBottomSheet(
        context: context,
        isDismissible: false,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (context) => _buildSuccessSheet(),
      );

      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) {
          Navigator.pop(context); // close sheet
          Navigator.pop(context); // return to dashboard
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.toString()), backgroundColor: sosRed));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgSurface,
      appBar: PortalAppBar(title: "Register Bus"),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _plateController,
              style: GoogleFonts.inter(color: textDark),
              decoration: InputDecoration(
                labelText: "Plate Number",
                hintText: "e.g. NB-1234",
                hintStyle: GoogleFonts.inter(color: textMuted),
                filled: true,
                fillColor: bgWhite,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              ),
            ),
            const SizedBox(height: 24),
            Text("Bus Type",
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: textDark)),
            const SizedBox(height: 10),
            Row(
              children: [
                _buildTypeCard("AC", Icons.ac_unit_rounded),
                const SizedBox(width: 16),
                _buildTypeCard("Non-AC", Icons.air_rounded),
              ],
            ),
            const SizedBox(height: 24),
            DropdownButtonFormField<String>(
              decoration: InputDecoration(
                labelText: "Select Route",
                filled: true,
                fillColor: bgWhite,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              ),
              value: _selectedRouteId,
              items: _routes.map<DropdownMenuItem<String>>((r) {
                return DropdownMenuItem(
                    value: r['id'],
                    child: Text("${r['routeNumber']} - ${r['name']}"));
              }).toList(),
              onChanged: (val) => setState(() => _selectedRouteId = val),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                  color: bgWhite, borderRadius: BorderRadius.circular(16)),
              child: SwitchListTile(
                title: Text("Enable Seat Booking",
                    style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600, color: textDark)),
                subtitle: Text("Allow users to choose seats online",
                    style: GoogleFonts.inter(fontSize: 12, color: textMuted)),
                activeColor: primaryBlue,
                value: _seatBookingEnabled,
                onChanged: (val) => setState(() => _seatBookingEnabled = val),
              ),
            ),
            if (_seatBookingEnabled) ...[
              const SizedBox(height: 24),
              Text("Setup Seat Plan",
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: textDark)),
              Text("Tap to enable or label seats",
                  style: GoogleFonts.inter(fontSize: 12, color: textMuted)),
              const SizedBox(height: 16),
              _buildSeatGrid(),
            ],
            const SizedBox(height: 24),
            Text("Time Slots",
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: textDark)),
            const SizedBox(height: 12),
            _buildTimeSlots(),
            const SizedBox(height: 32),
            const SizedBox(height: 40),
            Container(
              width: double.infinity,
              height: 54,
              decoration: BoxDecoration(
                gradient: primaryGradient,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                      color: primaryBlue.withOpacity(0.25),
                      blurRadius: 15,
                      offset: const Offset(0, 8)),
                ],
              ),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: _isLoading ? null : _submit,
                child: _isLoading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Text("Register Bus",
                        style: GoogleFonts.poppins(
                            fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeCard(String label, IconData icon) {
    final typeVal = label == "AC" ? "AC" : "NON_AC";
    final isSelected = _busType == typeVal;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _busType = typeVal),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 20),
          decoration: BoxDecoration(
            color: isSelected ? bgWhite : bgWhite.withOpacity(0.5),
            border: Border.all(
                color: isSelected ? primaryBlue : Colors.transparent, width: 2),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              if (isSelected)
                BoxShadow(
                    color: primaryBlue.withOpacity(0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4)),
            ],
          ),
          child: Column(
            children: [
              Icon(icon, color: isSelected ? primaryBlue : textMuted, size: 28),
              const SizedBox(height: 8),
              Text(label,
                  style: GoogleFonts.inter(
                      color: isSelected ? primaryBlue : textMuted,
                      fontWeight:
                          isSelected ? FontWeight.w800 : FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSeatGrid() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: surfaceBlue, borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: List.generate(
            10,
            (r) => Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(4, (c) {
                    final isSet = _seatPlan[r][c].isNotEmpty;
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          if (isSet)
                            _seatPlan[r][c] = "";
                          else
                            _seatPlan[r][c] =
                                "${r + 1}${String.fromCharCode(65 + c)}";
                        });
                      },
                      child: Container(
                        width: 40,
                        height: 40,
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: isSet ? primaryBlue : Colors.white,
                          border: Border.all(
                              color:
                                  isSet ? primaryBlue : Colors.grey.shade300),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Center(
                          child: Text(
                            isSet ? _seatPlan[r][c] : "",
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    );
                  }),
                )),
      ),
    );
  }

  Widget _buildTimeSlots() {
    final slots = ["06:00", "09:00", "14:00", "18:00"];
    return Wrap(
      spacing: 10,
      children: slots
          .map((s) => FilterChip(
                label: Text(s),
                selected: _selectedTimeSlots.contains(s),
                onSelected: (_) => _toggleTimeSlot(s),
                selectedColor: primaryBlue.withOpacity(0.2),
                checkmarkColor: primaryBlue,
              ))
          .toList(),
    );
  }

  Widget _buildSuccessSheet() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: successGreen.withOpacity(0.1), shape: BoxShape.circle),
            child: const Icon(Icons.check_circle_rounded,
                color: successGreen, size: 64),
          ),
          const SizedBox(height: 24),
          Text("Registration Successful!",
              style: GoogleFonts.poppins(
                  fontSize: 22, fontWeight: FontWeight.w800, color: textDark)),
          const SizedBox(height: 12),
          Text(
              "Your bus has been submitted for approval. You can track its status on your dashboard.",
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(color: textMuted, height: 1.5)),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}
