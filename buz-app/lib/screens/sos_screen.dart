// Purpose: Builds the Sos screen for the sos area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';

class SosScreen extends StatefulWidget {
  const SosScreen({super.key});

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  static const String _contactNameKey = 'emergency_contact_name';
  static const String _contactPhoneKey = 'emergency_contact_phone';
  static const String _authoritiesNumber = '119';

  String? _contactName;
  String? _contactPhone;
  bool _isSendingSos = false;
  bool _isSharingLocation = false;

  @override
  void initState() {
    super.initState();
    loadSavedEmergencyContact();
  }

  Future<void> loadSavedEmergencyContact() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _contactName = prefs.getString(_contactNameKey);
      _contactPhone = prefs.getString(_contactPhoneKey);
    });
  }

  Future<void> saveEmergencyContact(String name, String phone) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_contactNameKey, name.trim());
    await prefs.setString(_contactPhoneKey, phone.trim());
    if (!mounted) return;
    setState(() {
      _contactName = name.trim();
      _contactPhone = phone.trim();
    });
    _showMessage('Emergency contact saved.');
  }

  Future<Position?> getCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _showMessage('Location services are disabled. Please turn on GPS.');
      return null;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      _showMessage('Location permission denied. SOS needs location access.');
      return null;
    }

    if (permission == LocationPermission.deniedForever) {
      _showMessage(
          'Location permission is permanently denied. Enable it in settings.');
      return null;
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.best),
    );
  }

  Future<void> shareLiveLocation() async {
    if (!_hasEmergencyContact) {
      _showMessage('Select an emergency contact first.');
      return;
    }

    setState(() => _isSharingLocation = true);
    try {
      final position = await getCurrentLocation();
      if (position == null) return;

      final message = _buildEmergencyMessage(position);
      await _openSms(_contactPhone!, message);
    } finally {
      if (mounted) setState(() => _isSharingLocation = false);
    }
  }

  Future<void> callEmergencyContact() async {
    if (!_hasEmergencyContact) {
      _showMessage('Select an emergency contact first.');
      return;
    }

    await _openDialer(_contactPhone!);
  }

  Future<void> callAuthorities() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Call Authorities?',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'This will open the phone dialer for $_authoritiesNumber. It will not call automatically.',
          style: GoogleFonts.inter(color: textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: sosRed),
            child: const Text('Open Dialer'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _openDialer(_authoritiesNumber);
    }
  }

  Future<void> triggerSos() async {
    if (!_hasEmergencyContact) {
      _showMessage('Select an emergency contact first.');
      return;
    }

    setState(() => _isSendingSos = true);
    try {
      final position = await getCurrentLocation();
      if (position == null) return;

      final message = _buildEmergencyMessage(position);
      await _openSms(_contactPhone!, message);
      _showMessage('SOS message opened. Send it to alert your contact.');
    } finally {
      if (mounted) setState(() => _isSendingSos = false);
    }
  }

  bool get _hasEmergencyContact =>
      (_contactName?.isNotEmpty ?? false) &&
      (_contactPhone?.isNotEmpty ?? false);

  String _buildMapLink(Position position) {
    return 'https://www.google.com/maps/search/?api=1&query=${position.latitude},${position.longitude}';
  }

  String _buildEmergencyMessage(Position position) {
    return 'Emergency SOS! I need help. My current location is: ${_buildMapLink(position)}';
  }

  Future<void> _openSms(String phone, String message) async {
    final uri = Uri(
      scheme: 'sms',
      path: phone,
      queryParameters: {'body': message},
    );

    if (!await launchUrl(uri)) {
      _showMessage('Could not open SMS app on this device.');
    }
  }

  Future<void> _openDialer(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (!await launchUrl(uri)) {
      _showMessage('Could not open the phone dialer on this device.');
    }
  }

  Future<void> _showContactForm() async {
    final nameController = TextEditingController(text: _contactName ?? '');
    final phoneController = TextEditingController(text: _contactPhone ?? '');
    final formKey = GlobalKey<FormState>();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: bgWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Emergency Contact',
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: textDark,
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: nameController,
                  decoration: _inputDecoration('Name'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a name'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: _inputDecoration('Phone number'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a phone number'
                      : null,
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      if (!formKey.currentState!.validate()) return;
                      await saveEmergencyContact(
                        nameController.text,
                        phoneController.text,
                      );
                      if (context.mounted) Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      'Save Contact',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: bgSurface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgSurface,
      appBar: AppBar(
        backgroundColor: bgWhite,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'Emergency SOS',
          style: GoogleFonts.poppins(
            color: textDark,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          children: [
            Text(
              'Press and hold or tap the SOS button in an emergency.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 15,
                height: 1.4,
                color: textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 28),
            Center(
              child: GestureDetector(
                onTap: _isSendingSos ? null : triggerSos,
                onLongPress: _isSendingSos ? null : triggerSos,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 210,
                  height: 210,
                  decoration: BoxDecoration(
                    color: sosRed,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: sosRed.withValues(alpha: 0.35),
                        blurRadius: 32,
                        spreadRadius: 8,
                      ),
                    ],
                  ),
                  child: Center(
                    child: _isSendingSos
                        ? const CircularProgressIndicator(color: Colors.white)
                        : Text(
                            'SOS',
                            style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontSize: 54,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0,
                            ),
                          ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 30),
            _buildContactCard(),
            const SizedBox(height: 18),
            _buildActionButton(
              icon: Icons.person_add_alt_1_rounded,
              label: 'Select Emergency Contact',
              onPressed: _showContactForm,
            ),
            _buildActionButton(
              icon: Icons.location_on_rounded,
              label: _isSharingLocation
                  ? 'Getting Location...'
                  : 'Share Live Location',
              onPressed: _isSharingLocation ? null : shareLiveLocation,
            ),
            _buildActionButton(
              icon: Icons.call_rounded,
              label: 'Call Emergency Contact',
              onPressed: callEmergencyContact,
            ),
            _buildActionButton(
              icon: Icons.local_police_rounded,
              label: 'Call Authorities',
              isDanger: true,
              onPressed: callAuthorities,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContactCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: sosRed.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.health_and_safety_rounded, color: sosRed),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _hasEmergencyContact ? _contactName! : 'No contact selected',
                  style: GoogleFonts.poppins(
                    color: textDark,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _hasEmergencyContact
                      ? _contactPhone!
                      : 'Add someone who should receive your SOS.',
                  style: GoogleFonts.inter(color: textMuted, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    bool isDanger = false,
  }) {
    final color = isDanger ? sosRed : primaryBlue;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: onPressed,
          icon: Icon(icon, color: color),
          label: Text(label),
          style: OutlinedButton.styleFrom(
            foregroundColor: color,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            side: BorderSide(color: color.withValues(alpha: 0.25)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle: GoogleFonts.inter(
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
        ),
      ),
    );
  }
}
