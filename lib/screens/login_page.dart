import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import 'join_business_page.dart';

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

  Future<void> _openJoinBusiness() async {
    final joined = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const JoinBusinessPage()),
    );
    if (!mounted) return;
    if (joined == true) {
      if (widget.onLoginSuccess != null) {
        widget.onLoginSuccess!();
      } else {
        widget.onSkipOffline();
      }
    }
  }

  Future<void> _handleGoogleLogin({bool openJoinAfter = false}) async {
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
        if (openJoinAfter) {
          await _openJoinBusiness();
        } else if (widget.onLoginSuccess != null) {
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

  Future<void> _handleDeleteAccount() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Account Permanently Delete Karein?'),
        content: const Text(
          'Aapka login account, cloud backup, lending data aur solo business ka sara data server se hamesha ke liye delete ho jayega. Shared business mein doosre partner ka data safe rahega.\n\nYe action wapas nahi ho sakta.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Haan, Delete Karein'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _auth.deleteAccount();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Account aur server data permanently delete ho gaya.'),
        ),
      );
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _openJoinBusiness,
                        icon: const Icon(Icons.group_add_rounded),
                        label: const Text('Partner Code se Judein'),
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
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: Colors.red),
                        onPressed: _busy ? null : _handleDeleteAccount,
                        icon: const Icon(Icons.delete_forever_rounded),
                        label: const Text('Account Permanently Delete Karein'),
                      ),
                    ),
                  ] else ...[
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        onPressed: _busy ? null : () => _handleGoogleLogin(),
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
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _handleGoogleLogin(openJoinAfter: true),
                        icon: const Icon(Icons.group_add_rounded),
                        label: const Text('Partner Code se Judein'),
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