// Purpose: Builds the Driver Select screen for the driver area of the Flutter app.
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../constants.dart';
import '../../widgets/portal_app_bar.dart';

class DriverSelectScreen extends StatefulWidget {
  const DriverSelectScreen({super.key});

  @override
  State<DriverSelectScreen> createState() => _DriverSelectScreenState();
}

class _DriverSelectScreenState extends State<DriverSelectScreen> {
  final ApiService _apiService = ApiService();
  Map<String, dynamic>? _busInfo;
  String? _busSessionToken;
  List<dynamic> _drivers = [];
  bool _isLoading = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_busInfo == null) {
      final args =
          ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      if (args != null) {
        _busInfo = args['busInfo'];
        _busSessionToken = args['busSessionToken'];
        _fetchDrivers();
      }
    }
  }

  Future<void> _fetchDrivers() async {
    try {
      final drivers = await _apiService
          .get('/api/driver/assigned-drivers/${_busInfo!['id']}');
      setState(() {
        _drivers = drivers;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
        setState(() => _isLoading = false);
      }
    }
  }

  void _showPinDialog(dynamic driver) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: _PinValidationSheet(
          driver: driver,
          apiService: _apiService,
          onSuccess: (driverName) {
            Navigator.pop(context); // Close sheet
            Navigator.pushReplacementNamed(context, '/journey-dashboard',
                arguments: {
                  'busInfo': _busInfo,
                  'driverId': driver['id'],
                  'driverName': driverName,
                  'busSessionToken': _busSessionToken
                });
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_busInfo == null || _isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: surfaceBlue,
      appBar: PortalAppBar(title: 'Select Driver'),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: primaryBlue,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Text(_busInfo!['plateNumber'],
                      style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Colors.white)),
                  const SizedBox(height: 8),
                  Text(_busInfo!['routeName'],
                      style:
                          const TextStyle(fontSize: 16, color: Colors.white70)),
                ],
              ),
            ),
            const SizedBox(height: 32),
            Text(
              "Who is driving today?",
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.bold, color: textDark),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _drivers.isEmpty
                  ? const Center(
                      child: Text("No approved drivers assigned to this bus."))
                  : ListView.builder(
                      itemCount: _drivers.length,
                      itemBuilder: (context, index) {
                        final driver = _drivers[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          child: ListTile(
                            leading: CircleAvatar(
                                backgroundColor: surfaceBlue,
                                child: Icon(Icons.person, color: textDark)),
                            title: Text(driver['name'],
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 18)),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _showPinDialog(driver),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PinValidationSheet extends StatefulWidget {
  final dynamic driver;
  final ApiService apiService;
  final Function(String driverName) onSuccess;

  const _PinValidationSheet(
      {required this.driver,
      required this.apiService,
      required this.onSuccess});

  @override
  State<_PinValidationSheet> createState() => _PinValidationSheetState();
}

class _PinValidationSheetState extends State<_PinValidationSheet> {
  final _pinController = TextEditingController();
  bool _isLoading = false;

  Future<void> _verifyPin() async {
    if (_pinController.text.length != 4) return;

    setState(() => _isLoading = true);
    try {
      final response = await widget.apiService.post('/api/driver/verify-pin',
          {'driverId': widget.driver['id'], 'pin': _pinController.text});
      if (response['verified'] == true) {
        widget.onSuccess(response['driverName']);
      }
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
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text("Enter PIN for ${widget.driver['name']}",
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 24),
          TextField(
            controller: _pinController,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 4,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, letterSpacing: 8),
            decoration: const InputDecoration(border: OutlineInputBorder()),
            onChanged: (val) {
              if (val.length == 4) _verifyPin();
            },
          ),
          const SizedBox(height: 16),
          if (_isLoading) const CircularProgressIndicator(),
        ],
      ),
    );
  }
}
