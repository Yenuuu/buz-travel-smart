import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../constants.dart';
import '../../services/api_service.dart';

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
        if (isNic) _nicFile = File(image.path);
        else _licenseFile = File(image.path);
      });
    }
  }

  Future<void> _submit() async {
    if (_nameController.text.isEmpty || _nicController.text.isEmpty || _pinController.text.length != 4) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please fill all fields and 4-digit PIN")));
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: sosRed));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Register Driver")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(controller: _nameController, decoration: const InputDecoration(labelText: "Driver Name")),
            const SizedBox(height: 16),
            TextField(controller: _nicController, decoration: const InputDecoration(labelText: "NIC Number")),
            const SizedBox(height: 24),
            
            _buildUploadSection("NIC Photo", _nicFile, () => _pickImage(true)),
            const SizedBox(height: 16),
            _buildUploadSection("License Photo", _licenseFile, () => _pickImage(false)),
            
            const SizedBox(height: 24),
            TextField(
              controller: _pinController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: const InputDecoration(
                labelText: "Driver's device PIN",
                hintText: "4-digit numeric PIN",
                counterText: "",
              ),
            ),
            const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _isLoading ? null : _submit,
                child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text("Register Driver"),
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
              Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onTap,
                icon: const Icon(Icons.upload_file),
                label: Text(file == null ? "Upload Photo" : "Change Photo"),
              ),
            ],
          ),
        ),
        if (file != null) ...[
          const SizedBox(width: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.file(file, width: 80, height: 60, fit: BoxFit.cover),
          ),
        ]
      ],
    );
  }

  Widget _buildSuccessView() {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.verified_user, color: successGreen, size: 80),
              const SizedBox(height: 24),
              const Text("Submitted for Admin Approval", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              const Text("The registration details for the driver have been sent. You will be notified once they are approved.", textAlign: TextAlign.center),
              const SizedBox(height: 40),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Back to Dashboard", style: TextStyle(color: primaryBlue, fontWeight: FontWeight.bold)),
              )
            ],
          ),
        ),
      ),
    );
  }
}
