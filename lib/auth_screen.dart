// lib/auth_screen.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _isSignUp = false;
  bool _busy = false;
  bool _hidePass = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid) return;
    setState(() { _busy = true; _error = null; });

    try {
      if (_isSignUp) {
        // Create account
        final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: _email.text.trim(),
          password: _pass.text.trim(),
        );
        // Update displayName in Auth Profile (optional but nice)
        await cred.user!.updateDisplayName(_name.text.trim());

        // Create/merge profile in Firestore
        await FirebaseFirestore.instance.collection('users').doc(cred.user!.uid).set({
          'profile': {
            'name': _name.text.trim(),
            'createdAt': FieldValue.serverTimestamp(),
          },
          'settings': {
            'provider': 'openai',
            'model': 'gpt-4o-mini',
            'temperature': 0.2,
            'defaultSource': 'fr',
            'defaultTarget': 'ar',
            'jsonMode': true,
            'dialect': {
              'enabled': true,
              'name': 'palestinian',
            },
          },
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } else {
        // Sign in
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: _email.text.trim(),
          password: _pass.text.trim(),
        );
        await ensureUserDocSeeded();
      }
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.message ?? e.code);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _isSignUp ? 'Create your account' : 'Welcome back';
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            elevation: 2,
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(title, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(
                    _isSignUp
                        ? 'Sign up to start saving your translations'
                        : 'Sign in to access your vocabulary',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),

                  if (_isSignUp) TextFormField(
                    controller: _name,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Name or nickname',
                      prefixIcon: Icon(Icons.person),
                    ),
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Please enter at least 2 characters'
                        : null,
                  ),

                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email),
                    ),
                    validator: (v) {
                      final t = v?.trim() ?? '';
                      if (t.isEmpty) return 'Email is required';
                      if (!t.contains('@') || !t.contains('.')) return 'Enter a valid email';
                      return null;
                    },
                  ),

                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _pass,
                    obscureText: _hidePass,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _hidePass = !_hidePass),
                        icon: Icon(_hidePass ? Icons.visibility : Icons.visibility_off),
                      ),
                    ),
                    validator: (v) {
                      final t = v ?? '';
                      if (t.length < 6) return 'Use at least 6 characters';
                      return null;
                    },
                  ),

                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  ],

                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Text(_isSignUp ? 'Create account' : 'Sign in'),
                    ),
                  ),

                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _busy ? null : () => setState(() => _isSignUp = !_isSignUp),
                    child: Text(_isSignUp
                        ? 'Already have an account? Sign in'
                        : 'New here? Create an account'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> ensureUserDocSeeded() async {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  final ref = FirebaseFirestore.instance.collection('users').doc(uid);
  final snap = await ref.get();

  final hasSettings = snap.exists && (snap.data()?['settings'] is Map);
  if (!hasSettings) {
    await ref.set({
      'settings': {
        'provider': 'openai',
        'model': 'gpt-4o-mini',
        'temperature': 0.2,
        'defaultSource': 'fr',
        'defaultTarget': 'ar',
        'jsonMode': true,
        'dialect': {'enabled': true, 'name': 'palestinian'},
      },
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}