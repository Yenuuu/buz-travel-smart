// Purpose: Builds the Register Driver screen for the owner area of the Flutter app.
import 'dart:convert';
import 'dart:typed_data';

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

  XFile? _nicFrontFile;
  XFile? _nicBackFile;
  XFile? _licenseFrontFile;
  XFile? _licenseBackFile;
  final Map<String, Uint8List> _previewBytes = {};
  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _nicController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(String field) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 72,
      );
      if (image == null) return;

      final bytes = await image.readAsBytes();
      if (bytes.length > 3 * 1024 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Please choose a clear image smaller than 3 MB.'),
          backgroundColor: sosRed,
        ));
        return;
      }

      setState(() {
        _previewBytes[field] = bytes;
        switch (field) {
          case 'nicFront':
            _nicFrontFile = image;
            break;
          case 'nicBack':
            _nicBackFile = image;
            break;
          case 'licenseFront':
            _licenseFrontFile = image;
            break;
          case 'licenseBack':
            _licenseBackFile = image;
            break;
        }
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content:
            Text('Could not attach that image. Please use JPG, PNG, or WEBP.'),
        backgroundColor: sosRed,
      ));
    }
  }

  String _mimeTypeFor(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  Future<String> _toDataUrl(XFile file) async {
    final bytes = await file.readAsBytes();
    return 'data:${_mimeTypeFor(file.name)};base64,${base64Encode(bytes)}';
  }

  Future<void> _submit() async {
    if (_nameController.text.trim().isEmpty ||
        _nicController.text.trim().isEmpty ||
        _pinController.text.length != 4) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Please fill all fields and 4-digit PIN")));
      return;
    }

    if (_nicFrontFile == null ||
        _nicBackFile == null ||
        _licenseFrontFile == null ||
        _licenseBackFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              "Please attach NIC front/back and driver's license front/back images")));
      return;
    }

    setState(() => _isLoading = true);

    try {
      final nicFrontUrl = await _toDataUrl(_nicFrontFile!);
      final licenseFrontUrl = await _toDataUrl(_licenseFrontFile!);
      final body = {
        'name': _nameController.text.trim(),
        'nicNumber': _nicController.text.trim(),
        'nicImageUrl': nicFrontUrl,
        'nicBackImageUrl': await _toDataUrl(_nicBackFile!),
        'licenseImageUrl': licenseFrontUrl,
        'licenseBackImageUrl': await _toDataUrl(_licenseBackFile!),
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
            const SizedBox(height: 20),
            _buildInstructionCard(),
            const SizedBox(height: 20),
            _buildUploadSection(
              "NIC Front Side",
              _nicFrontFile,
              _previewBytes['nicFront'],
              () => _pickImage('nicFront'),
            ),
            const SizedBox(height: 14),
            _buildUploadSection(
              "NIC Back Side",
              _nicBackFile,
              _previewBytes['nicBack'],
              () => _pickImage('nicBack'),
            ),
            const SizedBox(height: 14),
            _buildUploadSection(
              "Driver's License Front Side",
              _licenseFrontFile,
              _previewBytes['licenseFront'],
              () => _pickImage('licenseFront'),
            ),
            const SizedBox(height: 14),
            _buildUploadSection(
              "Driver's License Back Side",
              _licenseBackFile,
              _previewBytes['licenseBack'],
              () => _pickImage('licenseBack'),
            ),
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
                      color: primaryBlue.withValues(alpha: 0.25),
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

  Widget _buildInstructionCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: primaryBlue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: primaryBlue.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, color: primaryBlue, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              "Please attach JPG, PNG, or WEBP images. Make sure every image is clear, visible, uncropped, and readable before submitting.",
              style: GoogleFonts.inter(
                color: textDark,
                height: 1.35,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUploadSection(
      String label, XFile? file, Uint8List? bytes, VoidCallback onTap) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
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
                const SizedBox(height: 6),
                Text(
                  file == null ? "No image attached yet" : file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(fontSize: 12, color: textMuted),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: onTap,
                  icon: const Icon(Icons.cloud_upload_outlined, size: 20),
                  label: Text(file == null ? "Upload Photo" : "Change Photo",
                      style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primaryBlue,
                    side: BorderSide(color: primaryBlue.withValues(alpha: 0.5)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                ),
              ],
            ),
          ),
          if (bytes != null) ...[
            const SizedBox(width: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child:
                  Image.memory(bytes, width: 82, height: 82, fit: BoxFit.cover),
            ),
          ],
        ],
      ),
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
                    color: successGreen.withValues(alpha: 0.1),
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
                  onPressed: () => Navigator.pushNamedAndRemoveUntil(
                    context,
                    '/owner-home',
                    (route) => false,
                  ),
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
