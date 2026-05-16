// Purpose: Builds the Forgot Password screen for the auth area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../constants.dart';
import '../../services/auth_service.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService();
  bool _codeSent = false;
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _devOtp;
  bool _initializedArgs = false;

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_emailController.text.trim().isEmpty) {
      _showError('Enter your email address.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final result = await _authService.requestPasswordReset(
        _emailController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _devOtp = result['devOtp']?.toString();
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Reset code sent.'),
        backgroundColor: primaryBlue,
      ));
    } catch (e) {
      _showError(e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initializedArgs) return;
    _initializedArgs = true;

    final args =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    final email = args?['email']?.toString().trim() ?? '';
    if (email.isNotEmpty) {
      _emailController.text = email;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Enter your account email on the login screen first.'),
            backgroundColor: warningAmber,
          ),
        );
        Navigator.pop(context);
      });
    }
  }

  Future<void> _resetPassword() async {
    if (_otpController.text.trim().length != 6 ||
        _passwordController.text.length < 8) {
      _showError('Enter the 6-digit OTP and a password with 8+ characters.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      await _authService.resetPassword(
        _emailController.text.trim(),
        _otpController.text.trim(),
        _passwordController.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Password reset successful. Please log in.'),
        backgroundColor: successGreen,
      ));
      Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
    } catch (e) {
      _showError(e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: sosRed),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgSurface,
      appBar: AppBar(
        backgroundColor: bgWhite,
        title: Text(
          'Forgot Password',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Image.asset('assets/images/buz_logo.png', width: 72, height: 72),
              const SizedBox(height: 24),
              Text(
                _codeSent ? 'Enter Reset Code' : 'Reset Your Password',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _codeSent
                    ? 'Use the OTP sent to your email and choose a new password.'
                    : 'We will send an OTP to the account email you entered on the login screen.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(color: textMuted),
              ),
              const SizedBox(height: 28),
              TextField(
                controller: _emailController,
                enabled: false,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Account email',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              if (_codeSent) ...[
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
                const SizedBox(height: 18),
                TextField(
                  controller: _otpController,
                  maxLength: 6,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'OTP code',
                    counterText: '',
                    prefixIcon: Icon(Icons.password_rounded),
                  ),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'New password',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      onPressed: () => setState(
                        () => _obscurePassword = !_obscurePassword,
                      ),
                      icon: Icon(_obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 28),
              SizedBox(
                height: 54,
                child: ElevatedButton(
                  onPressed: _isLoading
                      ? null
                      : (_codeSent ? _resetPassword : _sendCode),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    foregroundColor: Colors.white,
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(
                          _codeSent ? 'Reset Password' : 'Send OTP',
                          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                        ),
                ),
              ),
              if (_codeSent)
                TextButton(
                  onPressed: _isLoading ? null : _sendCode,
                  child: const Text('Resend OTP'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
