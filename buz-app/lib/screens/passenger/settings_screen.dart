import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../constants.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _pushNotifications = true;
  bool _emailNotifications = false;
  bool _locationUsage = true;
  String _language = "English";

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgSurface,
      appBar: AppBar(
        title: Text("Settings", style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: textDark, size: 20),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader("Notifications"),
            const SizedBox(height: 12),
            _buildSettingTile(
              "Push Notifications",
              "Receive alerts about your bus arrivals",
              Icons.notifications_active_outlined,
              Switch(
                value: _pushNotifications,
                onChanged: (val) => setState(() => _pushNotifications = val),
                activeColor: primaryBlue,
              ),
            ),
            _buildSettingTile(
              "Email Alerts",
              "Get weekly travel summaries",
              Icons.mail_outline_rounded,
              Switch(
                value: _emailNotifications,
                onChanged: (val) => setState(() => _emailNotifications = val),
                activeColor: primaryBlue,
              ),
            ),
            const SizedBox(height: 32),
            _buildSectionHeader("App Options"),
            const SizedBox(height: 12),
            _buildSettingTile(
              "Language",
              _language,
              Icons.language_rounded,
              const Icon(Icons.chevron_right_rounded, color: textMuted),
              onTap: () {},
            ),
            _buildSettingTile(
              "Location Services",
              "Used for finding nearby bus stops",
              Icons.location_on_outlined,
              Switch(
                value: _locationUsage,
                onChanged: (val) => setState(() => _locationUsage = val),
                activeColor: primaryBlue,
              ),
            ),
            const SizedBox(height: 32),
            _buildSectionHeader("About"),
            const SizedBox(height: 12),
            _buildSettingTile("Terms of Service", "", Icons.description_outlined, const Icon(Icons.chevron_right_rounded, color: textMuted), onTap: () {}),
            _buildSettingTile("Privacy Policy", "", Icons.lock_outline_rounded, const Icon(Icons.chevron_right_rounded, color: textMuted), onTap: () {}),
            _buildSettingTile("App Version", "v1.0.42", Icons.info_outline_rounded, null),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: GoogleFonts.poppins(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: primaryBlue,
      ),
    );
  }

  Widget _buildSettingTile(String title, String subtitle, IconData icon, Widget? trailing, {VoidCallback? onTap}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(16),
      ),
      child: ListTile(
        onTap: onTap,
        leading: Icon(icon, color: primaryBlue, size: 24),
        title: Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: textDark)),
        subtitle: subtitle.isNotEmpty ? Text(subtitle, style: GoogleFonts.inter(fontSize: 12, color: textMuted)) : null,
        trailing: trailing,
      ),
    );
  }
}
