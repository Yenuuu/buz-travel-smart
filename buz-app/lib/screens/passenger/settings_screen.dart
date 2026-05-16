// Purpose: Builds the Settings screen for the passenger area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../constants.dart';
import '../../services/theme_service.dart';
import 'legal_content_screen.dart';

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

  void _showLanguageSelector() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Select Language",
                style: GoogleFonts.poppins(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            _buildLangTile("English"),
            _buildLangTile("Sinhala (සිංහල)"),
            _buildLangTile("Tamil (தமிழ்)"),
          ],
        ),
      ),
    );
  }

  Widget _buildLangTile(String lang) {
    return ListTile(
      title: Text(lang, style: GoogleFonts.inter(fontWeight: FontWeight.w500)),
      leading: Icon(
          _language == lang ? Icons.check_circle : Icons.circle_outlined,
          color: primaryBlue),
      onTap: () {
        setState(() => _language = lang);
        Navigator.pop(context);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Language changed to $lang")));
      },
    );
  }

  void _showLegal(String title, String content) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => LegalContentScreen(title: title, content: content),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ThemeService.instance,
      builder: (context, _) => Scaffold(
        backgroundColor: bgSurface,
        appBar: AppBar(
          title: Text("Settings",
              style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
          centerTitle: true,
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Icon(Icons.arrow_back_ios_new_rounded,
                color: textDark, size: 20),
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
                "Dark Mode",
                ThemeService.instance.isDarkMode
                    ? "Using dark appearance"
                    : "Using light appearance",
                Icons.dark_mode_outlined,
                Switch(
                  value: ThemeService.instance.isDarkMode,
                  onChanged: (val) => ThemeService.instance.setDarkMode(val),
                  activeColor: primaryBlue,
                ),
              ),
              _buildSettingTile(
                "Language",
                _language,
                Icons.language_rounded,
                Icon(Icons.chevron_right_rounded, color: textMuted),
                onTap: _showLanguageSelector,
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
              _buildSettingTile(
                  "Terms of Service",
                  "Read our terms and conditions",
                  Icons.description_outlined,
                  Icon(Icons.chevron_right_rounded, color: textMuted),
                  onTap: () => _showLegal("Terms of Service",
                      "Welcome to BuZ! By using our platform, you agree to our terms... [Full content here]")),
              _buildSettingTile(
                  "Privacy Policy",
                  "How we protect your data",
                  Icons.lock_outline_rounded,
                  Icon(Icons.chevron_right_rounded, color: textMuted),
                  onTap: () => _showLegal("Privacy Policy",
                      "We value your privacy. We collect location data only during active trips to provide safety features... [Full content here]")),
              _buildSettingTile(
                  "App Version", "v1.0.42", Icons.info_outline_rounded, null),
            ],
          ),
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

  Widget _buildSettingTile(
      String title, String subtitle, IconData icon, Widget? trailing,
      {VoidCallback? onTap}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(16),
      ),
      child: ListTile(
        onTap: onTap,
        leading: Icon(icon, color: primaryBlue, size: 24),
        title: Text(title,
            style: GoogleFonts.inter(
                fontWeight: FontWeight.w600, color: textDark)),
        subtitle: subtitle.isNotEmpty
            ? Text(subtitle,
                style: GoogleFonts.inter(fontSize: 12, color: textMuted))
            : null,
        trailing: trailing,
      ),
    );
  }
}
