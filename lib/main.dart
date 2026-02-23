import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'; // 👈 add this
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart'; // 👈 add this

import 'firebase_options.dart';
import 'auth_screen.dart';     // your nice login/signup UI (with nickname)
import 'onboarding.dart';      // choose provider/model/temperature
import 'translate_page.dart';  // translator UI
import 'vocab_list_page.dart';
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  runApp(const App());
}

/*void setupFirebaseEmulators() {
  if (!kDebugMode) return;

  // On Android emulator, host machine's localhost is 10.0.2.2
  final host = defaultTargetPlatform == TargetPlatform.android
      ? '10.0.2.2'
      : 'localhost';

  // Functions emulator (region must match your function)
  final functions = FirebaseFunctions.instanceFor(region: 'europe-west1');
  functions.useFunctionsEmulator(host, 5001);
  debugPrint('✅ Functions emulator: $host:5001');

  // Firestore emulator
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
  debugPrint('✅ Firestore emulator: $host:8080');
}*/

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Vocab',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo),
      routes: {
        '/translate': (_) => const TranslatePage(),
        '/vocab': (_) => const VocabListPage(),   // 👈 add this
      },
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (_, snap) {
          if (!snap.hasData) return const AuthScreen(); // not logged in
          return const _PostLoginRouter();               // logged in → decide next
        },
      ),
    );
  }
}

/// After login, decide whether to show Onboarding or go straight to Translate.
class _PostLoginRouter extends StatelessWidget {
  const _PostLoginRouter({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('users').doc(uid).snapshots(),
      builder: (_, snap) {
        if (!snap.hasData) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final data = snap.data!.data() as Map<String, dynamic>?;

        final name = data?['profile']?['name'];
        final hasName = name is String && name.trim().isNotEmpty;
        final hasSettings = data?['settings'] is Map<String, dynamic>;

        // If user hasn't finished setup, show the onboarding page
        if (!hasName || !hasSettings) {
          return const OnboardingPage();
        }

        // Otherwise, go to the translator page
        return const TranslatePage();
      },
    );
  }
}