import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../constants.dart';

class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgSurface,
      appBar: AppBar(
        title: Text("Help & Support", style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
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
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: primaryGradient,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  const Icon(Icons.support_agent_rounded, color: Colors.white, size: 48),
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
                    style: GoogleFonts.inter(color: Colors.white.withOpacity(0.8), fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            _buildContactOption(
              "Live Chat",
              "Connect with an agent now",
              Icons.chat_bubble_outline_rounded,
              onTap: () {},
            ),
            _buildContactOption(
              "Call Support",
              "+1 (800) BUZ-SMART",
              Icons.phone_in_talk_outlined,
              onTap: () {},
            ),
            _buildContactOption(
              "Email Us",
              "support@buz.com",
              Icons.alternate_email_rounded,
              onTap: () {},
            ),
            const SizedBox(height: 32),
            Row(
              children: [
                Text("Popular FAQs", style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16)),
                const Spacer(),
                TextButton(onPressed: () {}, child: const Text("See all")),
              ],
            ),
            const SizedBox(height: 12),
            _buildFaqItem("How do I book a seat?"),
            _buildFaqItem("Can I cancel my journey?"),
            _buildFaqItem("How does live tracking work?"),
          ],
        ),
      ),
    );
  }

  Widget _buildContactOption(String title, String subtitle, IconData icon, {required VoidCallback onTap}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: ListTile(
        onTap: onTap,
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: surfaceBlue, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: primaryBlue, size: 22),
        ),
        title: Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: textDark)),
        subtitle: Text(subtitle, style: GoogleFonts.inter(fontSize: 13, color: textMuted)),
        trailing: const Icon(Icons.chevron_right_rounded, color: textMuted),
      ),
    );
  }

  Widget _buildFaqItem(String question) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: surfaceBlue),
      ),
      child: Row(
        children: [
          Expanded(child: Text(question, style: GoogleFonts.inter(fontWeight: FontWeight.w500, color: textDark))),
          const Icon(Icons.add_rounded, color: textMuted, size: 20),
        ],
      ),
    );
  }
}
