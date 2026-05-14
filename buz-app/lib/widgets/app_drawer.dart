import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../constants.dart';
import '../services/auth_service.dart';

class AppDrawer extends StatefulWidget {
  const AppDrawer({super.key});

  @override
  State<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends State<AppDrawer> {
  final AuthService _auth = AuthService();
  String _userName = 'Passenger';
  String _userInitial = 'P';

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    final user = await _auth.getCurrentUser();
    if (mounted && user != null) {
      setState(() {
        _userName = user['name'] ?? 'Passenger';
        _userInitial = _userName.isNotEmpty ? _userName[0].toUpperCase() : 'P';
      });
    }
  }

  void _logout() async {
    await _auth.logout();
    if (mounted) {
      Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
    }
  }

  void _openPassengerPage(String routeName) {
    final navigator = Navigator.of(context);
    navigator.pop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      navigator.pushNamed(routeName);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: bgSurface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: Column(
        children: [
          // ── Drawer Header ───────────────────────────────────────────
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 60, 24, 32),
            decoration: const BoxDecoration(gradient: primaryGradient),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 36,
                  backgroundColor: Colors.white,
                  child: Text(
                    _userInitial,
                    style: GoogleFonts.poppins(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: primaryBlue,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _userName,
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  "Verified Passenger",
                  style: GoogleFonts.inter(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),

          // ── Navigation Items ────────────────────────────────────────
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildDrawerItem(Icons.person_outline_rounded, "My Profile",
                    () => _openPassengerPage('/profile')),
                _buildDrawerItem(Icons.history_rounded, "Travel History",
                    () => _openPassengerPage('/history')),
                _buildDrawerItem(
                    Icons.payment_rounded,
                    "Payment Methods",
                    () => _openPassengerPage('/payment-methods')),
                _buildDrawerItem(Icons.settings_outlined, "Settings",
                    () => _openPassengerPage('/settings')),
                Divider(height: 32, thickness: 1, color: surfaceBlue),
                _buildDrawerItem(Icons.help_outline_rounded, "Help & Support",
                    () => _openPassengerPage('/support')),
                _buildDrawerItem(
                    Icons.info_outline_rounded, "About BuZ", () {}),
              ],
            ),
          ),

          // ── Logout ──────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: OutlinedButton.icon(
              onPressed: _logout,
              icon: const Icon(Icons.logout_rounded, color: sosRed, size: 20),
              label: Text("Logout",
                  style: GoogleFonts.poppins(
                      color: sosRed, fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: sosRed, width: 1.5),
                minimumSize: const Size(double.infinity, 50),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildDrawerItem(IconData icon, String title, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: textDark.withValues(alpha: 0.7), size: 22),
      title: Text(
        title,
        style: GoogleFonts.inter(
          color: textDark,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }
}
