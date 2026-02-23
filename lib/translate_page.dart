import 'package:flutter/material.dart';
// REMOVE: import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'response_page.dart';
import 'settings.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:crypto/crypto.dart' show sha256; // 👈 needed for normalizedKey

// 👇 Set this once with your Worker URL
const String kWorkerUrl = 'https://vocab-proxy.samar-alkhalil.workers.dev/';

class TranslatePage extends StatefulWidget {
  const TranslatePage({super.key});
  @override
  State<TranslatePage> createState() => _TranslatePageState();
}

class _TranslatePageState extends State<TranslatePage> {
  final textC = TextEditingController();

  bool busy = false;
  String? err;
  String? msa;
  String? dialectName;
  String? dialectText;

  late final Stream<DocumentSnapshot> _userDocStream =
  FirebaseFirestore.instance
      .collection('users')
      .doc(FirebaseAuth.instance.currentUser!.uid)
      .snapshots();

  @override
  void initState() {
    super.initState();
    textC.addListener(() => setState(() {})); // so button enables/disables live
  }

  @override
  void dispose() {
    textC.dispose();
    super.dispose();
  }

  Future<void> _translate({
    required String source,
    required String target,
    required Map<String, dynamic>? dialect,
    required String provider,            // 👈 NEW
    required String model,               // 👈 NEW
    required double temperature,         // 👈 NEW
  }) async {
    final input = textC.text.trim();
    if (input.isEmpty || busy) return;

    setState(() { busy = true; err = null; msa = null; dialectName = null; dialectText = null; });

    try {
      final user = FirebaseAuth.instance.currentUser!;
      final idToken = await user.getIdToken();

      final uri = Uri.parse(kWorkerUrl); // 👈 uses your constant

      final res = await http.post(
        uri,
        headers: {
          'Authorization': 'Bearer $idToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'text': input,
          'sourceLang': source,
          'targetLang': target,
          'jsonMode': true,
          'dialect': dialect ?? {'enabled': true, 'name': 'palestinian'},
          'provider': provider,          // 👈 pass provider
          'model': model,                // 👈 pass model
          'temperature': temperature,    // 👈 pass temperature
        }),
      );

      if (res.statusCode != 200) {
        setState(() => err = 'Proxy error: ${res.statusCode} ${res.body}');
        return;
      }

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final payload = data['translationJson'] as Map<String, dynamic>;
      final t = payload['translation'] as Map<String, dynamic>;

      setState(() {
        msa = (t['msa'] as String?)?.trim();
        final d = (t['dialect'] as Map?) ?? {};
        dialectName = (d['name'] as String?)?.trim();
        dialectText = (d['text'] as String?)?.trim();
      });

      // Optional: save to Firestore with idempotency
      final keyInput = [
        input, source, target, 'json',
        (dialect?['enabled'] == true) ? (dialect?['name'] ?? '') : ''
      ].map((s) => s.toString().trim().toLowerCase()).join('|');
      final normalizedKey = sha256.convert(utf8.encode(keyInput)).toString();

      final uid = user.uid;
      final dup = await FirebaseFirestore.instance
          .collection('vocab_entries')
          .where('userId', isEqualTo: uid)
          .where('normalizedKey', isEqualTo: normalizedKey)
          .limit(1)
          .get();

      if (dup.docs.isEmpty) {
        await FirebaseFirestore.instance.collection('vocab_entries').add({
          'userId': uid,
          'sourceLang': source,
          'targetLang': target,
          'text': input,
          'textLower': input.toLowerCase(),
          'translation': t['msa'] ?? '',
          'translationJson': payload,
          'dialect': {
            'name': dialect?['name'] ?? '',
            'text': (t['dialect'] as Map?)?['text'] ?? '',
          },
          'normalizedKey': normalizedKey,
          'provider': provider,   // 👈 store chosen provider
          'model': model,         // 👈 store chosen model
          'isLearned': false,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      // If you want to navigate to a response page that reads Firestore, do it here:
      // Navigator.of(context).push(MaterialPageRoute(builder: (_) => ResponsePage(docId: <newDocId>)));

    } catch (e) {
      setState(() => err = e.toString());
    } finally {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: _userDocStream,
      builder: (_, snap) {
        if (!snap.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final data = snap.data!.data() as Map<String, dynamic>?;
        final settings = (data?['settings'] as Map<String, dynamic>?) ?? {};
        final profile = (data?['profile'] as Map<String, dynamic>?) ?? {};
        final name = (profile['name'] as String?) ?? '';
        final provider = (settings['provider'] as String?)?.trim().toLowerCase() ?? 'openai';
        final model    = (settings['model'] as String?)?.trim() ?? 'gpt-4o-mini';
        final temperature = ((settings['temperature'] as num?)?.toDouble()) ?? 0.1;
        final source =
            (settings['defaultSource'] as String?)?.trim().toLowerCase() ?? 'fr';
        final target =
            (settings['defaultTarget'] as String?)?.trim().toLowerCase() ?? 'ar';
        final dialect = (settings['dialect'] as Map<String, dynamic>?) ??
            {'enabled': true, 'name': 'palestinian'};
        final showDialect = dialect['enabled'] == true;

        final canTranslate = !busy && textC.text.trim().isNotEmpty;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: const Color(0xFF0093AF),
            title: Text(
              name.trim().isNotEmpty ? 'Salut, $name 👋' : 'Traducteur',
              style: const TextStyle(color: Colors.white),
            ),
            centerTitle: true,
            actions: [
              IconButton(
                icon: const Icon(Icons.book, color: Colors.white),
                tooltip: 'My Vocabulary',
                onPressed: () => Navigator.of(context).pushNamed('/vocab'),
              ),
              IconButton(
                icon: const Icon(Icons.settings, color: Colors.white),
                tooltip: 'Settings',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                },
              ),
              IconButton(
                icon: const Icon(Icons.logout, color: Colors.white),
                tooltip: 'Log out',
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Log out'),
                      content: const Text('Do you want to sign out?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Log out'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await FirebaseAuth.instance.signOut();
                  }
                },
              ),
            ],
          ),
          body: Container(
            width: double.infinity,
            height: double.infinity,
            color: const Color(0xFF0093AF),
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Français → Arabe',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Input field
                      TextField(
                        controller: textC,
                        decoration: InputDecoration(
                          hintText: 'Entrez un mot ou une expression',
                          fillColor: Colors.white,
                          filled: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _translate(
                          source: source,
                          target: target,
                          dialect: dialect,
                          provider: provider,           // 👈
                          model: model,                 // 👈
                          temperature: temperature,     // 👈
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Button outside input
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                            const Color(0xFFFFC107), // gold/yellow contrast
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: canTranslate
                              ? () => _translate(
                            source: source,
                            target: target,
                            dialect: dialect,
                            provider: provider,       // 👈
                            model: model,             // 👈
                            temperature: temperature, // 👈
                          )
                              : null,
                          child: busy
                              ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                              : const Text(
                            'Traduire',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      if (err != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          err!,
                          style: const TextStyle(color: Colors.redAccent),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      if (msa != null) ...[
                        const SizedBox(height: 24),
                        Text(
                          'Arabe standard (MSA)',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: Colors.white70),
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          msa!,
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(
                            fontSize: 28,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                      if (showDialect && (dialectText?.isNotEmpty ?? false)) ...[
                        const SizedBox(height: 24),
                        Text(
                          'Dialecte : ${dialectName ?? '—'}',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: Colors.white70),
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          dialectText!,
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(
                            fontSize: 28,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}