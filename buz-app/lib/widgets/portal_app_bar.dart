// Purpose: Provides a shared app bar for admin, owner, and driver portal screens.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../constants.dart';
import '../services/auth_service.dart';

class PortalAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  final bool showLogo;
  final bool showLogout;
  final PreferredSizeWidget? bottom;
  final VoidCallback? onLogout;

  PortalAppBar({
    super.key,
    required this.title,
    this.actions,
    this.showLogo = true,
    this.showLogout = true,
    this.bottom,
    this.onLogout,
  });

  final AuthService _auth = AuthService();

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: primaryBlue,
      elevation: 0,
      centerTitle: true,
      bottom: bottom,
      leading: Navigator.canPop(context)
          ? IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded,
                  color: Colors.white, size: 20),
              onPressed: () => Navigator.pop(context),
            )
          : null,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showLogo)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Image.asset(
                'assets/images/buz_logo.png',
                height: 28,
                width: 28,
                color: Colors.white, // Apply white color to logo for AppBar
              ),
            ),
          Text(
            title,
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ],
      ),
      actions: [
        ...?actions,
        if (showLogout)
          IconButton(
            icon:
                const Icon(Icons.logout_rounded, color: Colors.white, size: 22),
            tooltip: 'Logout',
            onPressed: onLogout ?? () => _handleLogout(context),
          ),
        const SizedBox(width: 8),
      ],
    );
  }

  void _handleLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Logout',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Text('Are you sure you want to log out?',
            style: GoogleFonts.inter()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: GoogleFonts.inter(color: textMuted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: sosRed),
            child:
                Text('Logout', style: GoogleFonts.inter(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _auth.logout();
      if (context.mounted) {
        Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
      }
    }
  }
}
