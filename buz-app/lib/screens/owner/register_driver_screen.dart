import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../constants.dart';
import '../../services/api_service.dart';
import '../../widgets/portal_app_bar.dart';

class RegisterDriverScreen extends StatefulWidget {
  const RegisterDriverScreen({super.key});

  @override
  State<RegisterDriverScreen> createState() => _RegisterDriverScreenState();
}

class _RegisterDriverScreenState extends State<RegisterDriverScreen> {
  final ApiService _apiService = ApiService();
  final _nameController = TextEditingController();
  final _nicController = TextEditingController();
  final _pinController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  File? _nicFile;
  File? _licenseFile;
  bool _isLoading = false;

  Future<void> _pickImage(bool isNic) async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      setState(() {
        if (isNic)
          _nicFile = File(image.path);
        else
          _licenseFile = File(image.path);
      });
    }
  }

  Future<void> _submit() async {
    if (_nameController.text.isEmpty ||
        _nicController.text.isEmpty ||
        _pinController.text.length != 4) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Please fill all fields and 4-digit PIN")));
      return;
    }

    setState(() => _isLoading = true);

    try {
      // In a real app, you'd upload images to S3/Cloudinary first and get URLs.
      // Here, we simulate by sending dummy URLs.
      final body = {
        'name': _nameController.text,
        'nicNumber': _nicController.text,
        'nicImageUrl': 'https://placeholder.lk/nic.jpg',
        'licenseImageUrl': 'https://placeholder.lk/license.jpg',
        'pin': _pinController.text,
      };

      await _apiService.post('/api/owner/register-driver', body);

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => _buildSuccessView()),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.toString()), backgroundColor: sosRed));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgSurface,
      appBar: PortalAppBar(title: "Register Driver"),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _nameController,
              style: GoogleFonts.inter(color: textDark),
              decoration: InputDecoration(
                labelText: "Driver Name",
                filled: true,
                fillColor: bgWhite,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nicController,
              style: GoogleFonts.inter(color: textDark),
              decoration: InputDecoration(
                labelText: "NIC Number",
                filled: true,
                fillColor: bgWhite,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              ),
            ),
            const SizedBox(height: 24),
            _buildUploadSection("NIC Photo", _nicFile, () => _pickImage(true)),
            const SizedBox(height: 16),
            _buildUploadSection(
                "License Photo", _licenseFile, () => _pickImage(false)),
            const SizedBox(height: 24),
            TextField(
              controller: _pinController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 4,
              style: GoogleFonts.inter(
                  color: textDark,
                  letterSpacing: 8,
                  fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                labelText: "Driver's device PIN",
                hintText: "4-digit numeric PIN",
                hintStyle: GoogleFonts.inter(
                    letterSpacing: 0,
                    fontWeight: FontWeight.normal,
                    color: textMuted),
                counterText: "",
                filled: true,
                fillColor: bgWhite,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              ),
            ),
            const SizedBox(height: 40),
            Container(
              width: double.infinity,
              height: 54,
              decoration: BoxDecoration(
                gradient: primaryGradient,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                      color: primaryBlue.withOpacity(0.25),
                      blurRadius: 15,
                      offset: const Offset(0, 8)),
                ],
              ),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: _isLoading ? null : _submit,
                child: _isLoading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Text("Register Driver",
                        style: GoogleFonts.poppins(
                            fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUploadSection(String label, File? file, VoidCallback onTap) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: GoogleFonts.inter(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: textDark)),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: onTap,
                icon: const Icon(Icons.cloud_upload_outlined, size: 20),
                label: Text(file == null ? "Upload Photo" : "Change Photo",
                    style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: primaryBlue,
                  side: BorderSide(color: primaryBlue.withOpacity(0.5)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
            ],
          ),
        ),
        if (file != null) ...[
          const SizedBox(width: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(file, width: 80, height: 80, fit: BoxFit.cover),
          ),
        ]
      ],
    );
  }

  Widget _buildSuccessView() {
    return Scaffold(
      backgroundColor: bgWhite,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                    color: successGreen.withOpacity(0.1),
                    shape: BoxShape.circle),
                child: const Icon(Icons.verified_user_rounded,
                    color: successGreen, size: 80),
              ),
              const SizedBox(height: 32),
              Text("Submitted for Approval",
                  style: GoogleFonts.poppins(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: textDark),
                  textAlign: TextAlign.center),
              const SizedBox(height: 16),
              Text(
                  "The registration details for the driver have been sent successfully. You will be notified once they are approved.",
                  style: GoogleFonts.inter(color: textMuted, height: 1.5),
                  textAlign: TextAlign.center),
              const SizedBox(height: 48),
              Container(
                width: double.infinity,
                height: 54,
                decoration: BoxDecoration(
                  gradient: primaryGradient,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: Text("Back to Dashboard",
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w700, fontSize: 16)),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }
}
