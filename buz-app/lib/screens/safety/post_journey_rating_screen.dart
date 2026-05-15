// Purpose: Builds the Post Journey Rating screen for the safety area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';

import '../../constants.dart';
import '../../services/api_service.dart';

class PostJourneyRatingScreen extends StatefulWidget {
  const PostJourneyRatingScreen({super.key});

  @override
  State<PostJourneyRatingScreen> createState() =>
      _PostJourneyRatingScreenState();
}

class _PostJourneyRatingScreenState extends State<PostJourneyRatingScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _api = ApiService();

  String? _journeyHistoryId;
  int _rating = 0;
  final TextEditingController _feedbackController = TextEditingController();
  bool _isSubmitting = false;

  late AnimationController _animController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _scaleAnimation =
        CurvedAnimation(parent: _animController, curve: Curves.elasticOut);
    _animController.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_journeyHistoryId == null) {
      final args =
          ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      if (args != null && args.containsKey('historyId')) {
        _journeyHistoryId = args['historyId'];
      }
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    _feedbackController.dispose();
    super.dispose();
  }

  Future<void> _submitRating() async {
    if (_rating == 0 || _journeyHistoryId == null) return;
    setState(() => _isSubmitting = true);

    try {
      await _api.patch('/api/history/$_journeyHistoryId/rate', {
        'rating': _rating,
        if (_feedbackController.text.trim().isNotEmpty)
          'feedback': _feedbackController.text.trim(),
      });
      if (mounted) {
        Navigator.popUntil(context, ModalRoute.withName('/passenger-home'));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not submit rating: $e')));
      }
    }
  }

  void _skip() {
    Navigator.popUntil(context, ModalRoute.withName('/passenger-home'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgWhite,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ScaleTransition(
                scale: _scaleAnimation,
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: successGreen.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check_circle,
                      color: successGreen, size: 50),
                ),
              ),
              const SizedBox(height: 24),
              Text('Journey Complete! 🎉',
                  style: GoogleFonts.poppins(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: textDark)),
              const SizedBox(height: 8),
              Text('How was your journey?',
                  style: GoogleFonts.inter(fontSize: 16, color: textMuted)),
              const SizedBox(height: 32),
              RatingBar.builder(
                initialRating: 0,
                minRating: 1,
                direction: Axis.horizontal,
                allowHalfRating: false,
                itemCount: 5,
                itemPadding: const EdgeInsets.symmetric(horizontal: 4.0),
                itemBuilder: (context, _) => const Icon(
                  Icons.star,
                  color: Color(0xFFF59E0B),
                ),
                onRatingUpdate: (rating) {
                  setState(() => _rating = rating.toInt());
                },
              ),
              const SizedBox(height: 32),
              TextField(
                controller: _feedbackController,
                maxLines: 3,
                style: GoogleFonts.inter(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Leave feedback (optional)',
                  hintStyle: GoogleFonts.inter(color: textMuted),
                  filled: true,
                  fillColor: surfaceBlue,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),
              const SizedBox(height: 48),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed:
                      (_rating == 0 || _isSubmitting) ? null : _submitRating,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    disabledBackgroundColor: surfaceBlue,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : Text('Submit & Exit',
                          style: GoogleFonts.inter(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.white)),
                ),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: _skip,
                child: Text('Skip',
                    style: GoogleFonts.inter(fontSize: 15, color: textMuted)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
