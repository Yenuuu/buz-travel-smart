// Purpose: Shows the floating BuZ assistant shortcut used on passenger screens.
import 'package:flutter/material.dart';
import '../constants.dart';

class AiAgentFab extends StatelessWidget {
  const AiAgentFab({super.key});

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      onPressed: () => Navigator.pushNamed(context, '/chatbot'),
      backgroundColor: bgWhite,
      elevation: 8,
      shape: const CircleBorder(),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: primaryBlue.withOpacity(0.1), width: 1.5),
        ),
        child: ClipOval(
          child: Image.asset(
            'assets/images/mr_buz.png',
            width: 48,
            height: 48,
            fit: BoxFit.cover,
            errorBuilder: (ctx, err, stack) => const Icon(
              Icons.smart_toy_rounded,
              color: primaryBlue,
              size: 28,
            ),
          ),
        ),
      ),
    );
  }
}
