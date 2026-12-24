import 'package:flutter/material.dart';
import '../services/auth_service.dart';

class LoginPage extends StatefulWidget {
  final VoidCallback onSkipOffline;
  final VoidCallback? onLoginSuccess;

  const LoginPage({
    super.key,
    required this.onSkipOffline,
    this.onLoginSuccess,
  });

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _auth = AuthService.instance;
  bool _busy = false;
  String? _error;

  Future<void> _handleGoogleLogin() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = await _auth.signInWithGoogle();
      if (!mounted) return;
      if (user != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Login successful: ${user.email ?? ''}')),
        );
        if (widget.onLoginSuccess != null) {
          widget.onLoginSuccess!();
        } else {
          setState(() {});
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleSignOut() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    await _auth.signOut();
    if (!mounted) return;
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final user = _auth.currentUser;

    return Scaffold(
      appBar: AppBar(title: const Text('Munim Cloud Account')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_done_rounded, size: 64),
                  const SizedBox(height: 12),
                  const Text(
                    'Munim Cloud Backup & Sync',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Google se login karne par aapka hisab cloud par safe rahega aur partners ke saath live sync hoga.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  if (user != null) ...[
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.verified_user, color: Colors.green),
                        title: Text(_auth.currentName),
                        subtitle: Text(_auth.currentEmail),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: widget.onSkipOffline,
                        child: const Text('App par Wapas Jayein'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: _busy ? null : _handleSignOut,
                        child: const Text('Logout Karein'),
                      ),
                    ),
                  ] else ...[
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _handleGoogleLogin,
                        icon: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.login_rounded),
                        label: Text(
                          _busy ? 'Login ho raha hai...' : 'Google se Login Karein',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        onPressed: _busy ? null : widget.onSkipOffline,
                        child: const Text('Abhi Offline Chalu Karein'),
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      style: const TextStyle(color: Colors.red),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}