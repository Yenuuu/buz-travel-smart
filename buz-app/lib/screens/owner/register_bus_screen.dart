import 'package:flutter/material.dart';
import '../../constants.dart';
import '../../services/api_service.dart';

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
  List<List<String>> _seatPlan = List.generate(10, (r) => List.generate(4, (c) => ""));
  List<String> _selectedTimeSlots = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadRoutes();
  }

  Future<void> _loadRoutes() async {
    try {
      // Changed to use the owner-accessible route listing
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please fill plate number and select a route")));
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
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: sosRed));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Register Bus")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _plateController,
              decoration: const InputDecoration(labelText: "Plate Number", hintText: "e.g. NB-1234"),
            ),
            const SizedBox(height: 20),
            const Text("Bus Type:", style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Row(
              children: [
                _buildTypeCard("AC", Icons.ac_unit),
                const SizedBox(width: 12),
                _buildTypeCard("Non-AC", Icons.air),
              ],
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              decoration: const InputDecoration(labelText: "Select Route"),
              value: _selectedRouteId,
              items: _routes.map<DropdownMenuItem<String>>((r) {
                return DropdownMenuItem(value: r['id'], child: Text("${r['routeNumber']} - ${r['name']}"));
              }).toList(),
              onChanged: (val) => setState(() => _selectedRouteId = val),
            ),
            const SizedBox(height: 20),
            SwitchListTile(
              title: const Text("Enable Seat Booking"),
              value: _seatBookingEnabled,
              onChanged: (val) => setState(() => _seatBookingEnabled = val),
            ),
            if (_seatBookingEnabled) ...[
              const SizedBox(height: 10),
              const Text("Setup Seat Plan:", style: TextStyle(fontWeight: FontWeight.bold)),
              const Text("Tap to label/enable seats", style: TextStyle(fontSize: 12, color: textMuted)),
              const SizedBox(height: 10),
              _buildSeatGrid(),
            ],
            const SizedBox(height: 20),
            const Text("Time Slots:", style: TextStyle(fontWeight: FontWeight.bold)),
            _buildTimeSlots(),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _isLoading ? null : _submit,
                child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text("Register Bus"),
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
      child: InkWell(
        onTap: () => setState(() => _busType = typeVal),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: isSelected ? surfaceBlue : Colors.white,
            border: Border.all(color: isSelected ? primaryBlue : Colors.grey.shade300),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Icon(icon, color: isSelected ? primaryBlue : textMuted),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(color: isSelected ? primaryBlue : textDark, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSeatGrid() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: List.generate(10, (r) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(4, (c) {
            final isSet = _seatPlan[r][c].isNotEmpty;
            return GestureDetector(
              onTap: () {
                setState(() {
                  if (isSet) _seatPlan[r][c] = "";
                  else _seatPlan[r][c] = "${r+1}${String.fromCharCode(65+c)}";
                });
              },
              child: Container(
                width: 40,
                height: 40,
                margin: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: isSet ? primaryBlue : Colors.white,
                  border: Border.all(color: isSet ? primaryBlue : Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Center(
                  child: Text(
                    isSet ? _seatPlan[r][c] : "",
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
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
      children: slots.map((s) => FilterChip(
        label: Text(s),
        selected: _selectedTimeSlots.contains(s),
        onSelected: (_) => _toggleTimeSlot(s),
        selectedColor: primaryBlue.withOpacity(0.2),
        checkmarkColor: primaryBlue,
      )).toList(),
    );
  }

  Widget _buildSuccessSheet() {
    return Container(
      padding: const EdgeInsets.all(24),
      height: 300,
      child: Column(
        children: [
          const Icon(Icons.check_circle, color: successGreen, size: 64),
          const SizedBox(height: 16),
          const Text("Registration Successful!", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text("Your bus NB-1234 has been submitted for approval.", textAlign: TextAlign.center),
          const SizedBox(height: 24),
          Image.network("https://img.freepik.com/premium-vector/city-bus-flat-vector-illustration-isolated-white-background_165429-417.jpg", height: 100),
        ],
      ),
    );
  }
}
