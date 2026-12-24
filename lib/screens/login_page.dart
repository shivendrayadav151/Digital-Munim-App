import 'package:flutter/material.dart';

class LoginPage extends StatelessWidget {
  final VoidCallback onSkipOffline;
  const LoginPage({super.key, required this.onSkipOffline});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Munim Login')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Cloud login Step 2 mein yahan judega.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onSkipOffline,
                child: const Text('Abhi Offline Chalu Karein'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}