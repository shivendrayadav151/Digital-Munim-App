import 'package:flutter/material.dart';

class JoinBusinessPage extends StatelessWidget {
  const JoinBusinessPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dukaan Join Karein')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            '6-character Invite Code se partner join karne ki screen Step 4 mein yahan banegi.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}