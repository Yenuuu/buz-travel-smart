import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/auth_service.dart';
import '../../services/api_service.dart';
import '../../constants.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

enum AuthMode { passenger, admin, device }

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService();
  final _apiService = ApiService();

  bool _isLoading = false;
  bool _obscurePass = true;
  AuthMode _authMode = AuthMode.passenger;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _forgotPassword() {
    // Only available for User modes
    if (_authMode == AuthMode.device) return;

    final resetEmailController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reset Password',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Enter your email or phone to receive a reset link.',
                style: GoogleFonts.inter(color: textMuted, fontSize: 13)),
            const SizedBox(height: 16),
            TextField(
              controller: resetEmailController,
              decoration: InputDecoration(
                hintText: 'email@example.com',
                prefixIcon: const Icon(Icons.email_outlined, size: 20),
                filled: true,
                fillColor: surfaceBlue,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: GoogleFonts.inter(color: textMuted)),
          ),
          ElevatedButton(
            onPressed: () {
              if (resetEmailController.text.isEmpty) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                      'Password reset link sent! Please check your inbox.'),
                  backgroundColor: primaryBlue,
                ),
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: primaryBlue),
            child: Text('Send Link',
                style: GoogleFonts.inter(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _handleLogin() async {
    if (_emailController.text.isEmpty || _passwordController.text.isEmpty) {
      String errorMsg = 'Please fill all fields';
      if (_authMode == AuthMode.device)
        errorMsg = 'Please enter Bus ID and Password';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMsg)),
      );
      return;
    }

    setState(() => _isLoading = true);

    if (_authMode == AuthMode.device) {
      await _executeDeviceLogin();
    } else {
      await _executeUserLogin();
    }
  }

  Future<void> _executeUserLogin() async {
    try {
      await _authService.login(
        _emailController.text.trim(),
        _passwordController.text,
      );
      if (!mounted) return;
      final user = await _authService.getCurrentUser();
      if (user != null) {
        final role = user['role'];
        if (role == 'PASSENGER') {
          Navigator.pushReplacementNamed(context, '/passenger-home');
        } else if (role == 'BUS_OWNER') {
          Navigator.pushReplacementNamed(context, '/owner-home');
        } else if (role == 'ADMIN') {
          Navigator.pushReplacementNamed(context, '/admin-home');
        } else {
          Navigator.pushReplacementNamed(context, '/login');
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: sosRed),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _executeDeviceLogin() async {
    try {
      final response = await _apiService.post(
        '/api/driver/bus-login',
        {
          'busId': _emailController.text.trim(),
          'password': _passwordController.text,
        },
        ignoreToken: true,
      );

      if (!mounted) return;

      if (response != null && response['busInfo'] != null) {
        Navigator.pushReplacementNamed(context, '/driver-select', arguments: {
          'busInfo': response['busInfo'],
          'busSessionToken': response['busSessionToken']
        });
      }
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 56),

              // ── BuZ pin logo ──────────────────────────────────────────
              Center(
                child: _BuZMiniPin(),
              ),
              const SizedBox(height: 28),

              // ── Heading ───────────────────────────────────────────────
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: Column(
                  key: ValueKey(_authMode),
                  children: [
                    Text(
                      _authMode == AuthMode.passenger
                          ? 'Welcome Back'
                          : (_authMode == AuthMode.admin
                              ? 'Management'
                              : 'Device Access'),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: textDark,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _authMode == AuthMode.passenger
                          ? 'Sign in to continue'
                          : (_authMode == AuthMode.admin
                              ? 'Admin & Owner Dashboard'
                              : 'Connect your bus terminal'),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        color: textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // ── White card form ───────────────────────────────────────
              Container(
                decoration: BoxDecoration(
                  color: bgWhite,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── 3-Way Mode Switcher ──
                    _buildModeSwitcher(),
                    const SizedBox(height: 28),

                    // Email / Phone / Plate Number field
                    Text(
                        _authMode == AuthMode.device
                            ? 'BUS PLATE NUMBER'
                            : 'EMAIL OR PHONE',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: textMuted,
                          letterSpacing: 1.2,
                        )),
                    const SizedBox(height: 8),
                    _buildTextField(
                      controller: _emailController,
                      hint: _authMode == AuthMode.device
                          ? 'e.g. NB-1234'
                          : (_authMode == AuthMode.passenger
                              ? 'Enter your email or phone'
                              : 'admin@buz.lk'),
                      prefixIcon: _authMode == AuthMode.device
                          ? Icons.directions_bus_filled_outlined
                          : Icons.person_outline_rounded,
                      keyboardType: _authMode == AuthMode.device
                          ? TextInputType.text
                          : TextInputType.emailAddress,
                    ),

                    const SizedBox(height: 20),

                    // Password field
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                            _authMode == AuthMode.device
                                ? 'DEVICE PASSWORD'
                                : 'PASSWORD',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: textMuted,
                              letterSpacing: 1.2,
                            )),
                        if (_authMode != AuthMode.device)
                          GestureDetector(
                            onTap: _forgotPassword,
                            child: Text('Forgot Password?',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: primaryBlue,
                                  fontWeight: FontWeight.w600,
                                )),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _buildTextField(
                      controller: _passwordController,
                      hint: '· · · · · · · · ·',
                      prefixIcon: Icons.lock_outline_rounded,
                      obscureText: _obscurePass,
                      suffixIcon: GestureDetector(
                        onTap: () =>
                            setState(() => _obscurePass = !_obscurePass),
                        child: Icon(
                          _obscurePass
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: textMuted,
                          size: 20,
                        ),
                      ),
                    ),

                    const SizedBox(height: 32),

                    // Login button
                    Container(
                      height: 56,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        gradient: primaryGradient,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: primaryBlue.withOpacity(0.2),
                            blurRadius: 12,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _handleLogin,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _authMode == AuthMode.device
                                    ? 'Unlock Device'
                                    : 'Login',
                                style: GoogleFonts.poppins(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // ── Sign up footer (only for Passenger mode) ──
              if (_authMode == AuthMode.passenger)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text("Don't have an account?",
                        style:
                            GoogleFonts.inter(color: textMuted, fontSize: 14)),
                    TextButton(
                      onPressed: () =>
                          Navigator.pushReplacementNamed(context, '/register'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.only(left: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text('Sign up',
                          style: GoogleFonts.inter(
                            color: primaryBlue,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          )),
                    ),
                  ],
                )
              else
                Center(
                  child: Text(
                    _authMode == AuthMode.device
                        ? "Note: Device credentials provided by Bus Owner."
                        : "Restricted to authorized personnel only.",
                    style: GoogleFonts.inter(
                        color: textMuted,
                        fontSize: 12,
                        fontStyle: FontStyle.italic),
                  ),
                ),

              const SizedBox(height: 48),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeSwitcher() {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: bgSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = constraints.maxWidth / 3;
          return Stack(
            children: [
              // ── Sliding Pill Indicator ──
              AnimatedPositioned(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeInOutBack,
                left: _authMode == AuthMode.passenger
                    ? 4
                    : (_authMode == AuthMode.admin
                        ? segmentWidth
                        : segmentWidth * 2 - 4),
                top: 4,
                bottom: 4,
                child: Container(
                  width: segmentWidth,
                  decoration: BoxDecoration(
                    color: bgWhite,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Clickable Labels ──
              Row(
                children: [
                  _buildSwitchTab(
                      label: 'Passenger',
                      isActive: _authMode == AuthMode.passenger,
                      onTap: () =>
                          setState(() => _authMode = AuthMode.passenger)),
                  _buildSwitchTab(
                      label: 'Admin / Owner',
                      isActive: _authMode == AuthMode.admin,
                      onTap: () => setState(() => _authMode = AuthMode.admin)),
                  _buildSwitchTab(
                      label: 'Bus Device',
                      isActive: _authMode == AuthMode.device,
                      onTap: () => setState(() => _authMode = AuthMode.device)),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSwitchTab(
      {required String label,
      required bool isActive,
      required VoidCallback onTap}) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          alignment: Alignment.center,
          color: Colors.transparent,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 300),
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              color: isActive ? primaryBlue : textMuted,
            ),
            child: Text(label, textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData prefixIcon,
    bool obscureText = false,
    Widget? suffixIcon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      style: GoogleFonts.inter(fontSize: 15, color: textDark),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.inter(color: textLight, fontSize: 14),
        prefixIcon: Icon(prefixIcon, color: textMuted, size: 20),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: surfaceBlue,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: primaryBlue, width: 1.5),
        ),
      ),
    );
  }
}

class _BuZMiniPin extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/buz_logo.png',
      width: 68,
      height: 68,
    );
  }
}
