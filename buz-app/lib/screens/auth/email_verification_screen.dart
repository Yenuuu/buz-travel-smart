// Purpose: Builds the Email Verification screen for the auth area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../constants.dart';
import '../../services/auth_service.dart';

class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({super.key});

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  final _otpController = TextEditingController();
  final _authService = AuthService();
  bool _isLoading = false;
  String? _email;
  String? _devOtp;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      _email ??= args['email']?.toString();
      _devOtp ??= args['devOtp']?.toString();
    }
  }

  @override
  void dispose() {
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final email = _email;
    if (email == null || email.isEmpty || _otpController.text.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Enter the 6-digit OTP sent to your email.'),
        backgroundColor: sosRed,
      ));
      return;
    }

    final navigator = Navigator.of(context);
    setState(() => _isLoading = true);
    try {
      await _authService.verifyEmail(email, _otpController.text.trim());
      if (!mounted) return;
      final user = await _authService.getCurrentUser();
      final role = user?['role'];
      navigator.pushNamedAndRemoveUntil(
        role == 'BUS_OWNER' ? '/owner-home' : '/passenger-home',
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: sosRed),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resend() async {
    final email = _email;
    if (email == null || email.isEmpty) return;
    setState(() => _isLoading = true);
    try {
      final result = await _authService.resendVerification(email);
      if (!mounted) return;
      setState(() => _devOtp = result['devOtp']?.toString());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Verification code sent.'),
        backgroundColor: primaryBlue,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: sosRed),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgSurface,
      appBar: AppBar(
        backgroundColor: bgWhite,
        title: Text(
          'Verify Email',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Image.asset('assets/images/buz_logo.png', width: 72, height: 72),
              const SizedBox(height: 24),
              Text(
                'Enter the code sent to',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(color: textMuted),
              ),
              const SizedBox(height: 4),
              Text(
                _email ?? '',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  color: textDark,
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
              if (_devOtp != null && _devOtp!.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Development OTP: $_devOtp',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    color: primaryBlue,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 28),
              TextField(
                controller: _otpController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 8,
                ),
                decoration: const InputDecoration(
                  counterText: '',
                  hintText: '000000',
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 54,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _verify,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    foregroundColor: Colors.white,
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(
                          'Verify and Continue',
                          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                        ),
                ),
              ),
              TextButton(
                onPressed: _isLoading ? null : _resend,
                child: const Text('Resend code'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
