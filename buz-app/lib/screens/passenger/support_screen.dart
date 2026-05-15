// Purpose: Builds the Support screen for the passenger area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../constants.dart';

class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  Future<void> _makeCall(String number) async {
    final Uri url = Uri.parse('tel:$number');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    }
  }

  Future<void> _sendEmail(String email) async {
    final Uri url = Uri.parse('mailto:$email');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgSurface,
      appBar: AppBar(
        title: Text("Help & Support",
            style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon:
              Icon(Icons.arrow_back_ios_new_rounded, color: textDark, size: 20),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: primaryGradient,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  const Icon(Icons.support_agent_rounded,
                      color: Colors.white, size: 48),
                  const SizedBox(height: 16),
                  Text(
                    "How can we help you?",
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Our support team is available 24/7 to assist you with your travels.",
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                        color: Colors.white.withOpacity(0.8), fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            _buildContactOption(
              "Live Chat",
              "Connect with an agent now",
              Icons.chat_bubble_outline_rounded,
              onTap: () => Navigator.pushNamed(context, '/chatbot'),
            ),
            _buildContactOption(
              "Call Support",
              buzAdminContactNo,
              Icons.phone_in_talk_outlined,
              onTap: () => _makeCall(buzAdminContactNo),
            ),
            _buildContactOption(
              "Email Us",
              buzAdminEmail,
              Icons.alternate_email_rounded,
              onTap: () => _sendEmail(buzAdminEmail),
            ),
            _buildContactOption(
              "Administration Office",
              "$buzAdminName - $buzAdminLocation",
              Icons.location_on_outlined,
              onTap: () {},
            ),
            const SizedBox(height: 32),
            Row(
              children: [
                Text("Popular FAQs",
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w700, fontSize: 16)),
                const Spacer(),
                TextButton(onPressed: () {}, child: const Text("See all")),
              ],
            ),
            const SizedBox(height: 12),
            _buildFaqItem("How do I book a seat?",
                "Select your route in the home screen, choose an AC bus with seat plan enabled, and select your preferred seat before completing the booking."),
            _buildFaqItem("Can I cancel my journey?",
                "Yes, journeys can be cancelled up to 1 hour before departure for a full refund. Visit your travel history to manage cancellations."),
            _buildFaqItem("How does live tracking work?",
                "Our buses are equipped with GPS tracking. Once a trip is active, you can see the bus location in real-time on your map along with estimated arrival times."),
          ],
        ),
      ),
    );
  }

  Widget _buildContactOption(String title, String subtitle, IconData icon,
      {required VoidCallback onTap}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.02),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      child: ListTile(
        onTap: onTap,
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: surfaceBlue, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: primaryBlue, size: 22),
        ),
        title: Text(title,
            style: GoogleFonts.inter(
                fontWeight: FontWeight.w700, color: textDark)),
        subtitle: Text(subtitle,
            style: GoogleFonts.inter(fontSize: 13, color: textMuted)),
        trailing: Icon(Icons.chevron_right_rounded, color: textMuted),
      ),
    );
  }

  Widget _buildFaqItem(String question, String answer) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: surfaceBlue),
      ),
      child: ExpansionTile(
        title: Text(question,
            style: GoogleFonts.inter(
                fontWeight: FontWeight.w600, fontSize: 14, color: textDark)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedAlignment: Alignment.topLeft,
        children: [
          Text(answer,
              style: GoogleFonts.inter(
                  fontSize: 13, color: textMuted, height: 1.5)),
        ],
      ),
    );
  }
}
