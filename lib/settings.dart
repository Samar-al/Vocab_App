// lib/settings.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Extended model for user settings
class UserSettings {
  final String provider;    // 'openai' | 'mistral' | 'deepseek'
  final String model;       // e.g. 'gpt-4o-mini'
  final double temperature; // 0..1
  final String defaultSource;      // e.g. 'fr'
  final String defaultTarget;      // e.g. 'ar'
  final bool jsonMode;             // make LLM reply in JSON
  final bool dialectEnabled;       // include dialect version
  final String dialectName;        // e.g. 'palestinian'

  const UserSettings({
    required this.provider,
    required this.model,
    required this.temperature,
    required this.defaultSource,
    required this.defaultTarget,
    required this.jsonMode,
    required this.dialectEnabled,
    required this.dialectName,
  });

  Map<String, dynamic> toMap() => {
    'provider': provider,
    'model': model,
    'temperature': temperature,
    'defaultSource': defaultSource,
    'defaultTarget': defaultTarget,
    'jsonMode': jsonMode,
    'dialect': {
      'enabled': dialectEnabled,
      'name': dialectName,
    },
  };

  static UserSettings fromMap(Map<String, dynamic>? m) {
    final settings = m ?? const {};
    final dialect = (settings['dialect'] as Map<String, dynamic>?) ?? const {};
    return UserSettings(
      provider: (settings['provider'] ?? 'openai') as String,
      model: (settings['model'] ?? 'gpt-4o-mini') as String,
      temperature: ((settings['temperature'] ?? 0.2) as num).toDouble(),
      defaultSource: (settings['defaultSource'] ?? 'fr') as String,
      defaultTarget: (settings['defaultTarget'] ?? 'ar') as String,
      jsonMode: (settings['jsonMode'] ?? true) as bool,
      dialectEnabled: (dialect['enabled'] ?? true) as bool,
      dialectName: (dialect['name'] ?? 'palestinian') as String,
    );
  }
}

/// Firestore helpers
Future<UserSettings> loadUserSettings() async {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  final doc =
  await FirebaseFirestore.instance.collection('users').doc(uid).get();
  final m = doc.data()?['settings'] as Map<String, dynamic>?;
  return UserSettings.fromMap(m);
}

Future<void> saveUserSettings(UserSettings s) async {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  await FirebaseFirestore.instance.collection('users').doc(uid).set({
    'settings': s.toMap(),
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));
}

/// UI: SettingsScreen — matches translate page styling
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final providers = const ['openai', 'mistral', 'deepseek'];
  final modelsByProvider = const {
    'openai': ['gpt-4o-mini', 'gpt-4o', 'gpt-5'],
    'mistral': ['mistral-small-latest', 'mistral-large-latest'],
    'deepseek': ['deepseek-chat', 'deepseek-reasoner'],
  };
  final langs = const ['fr', 'ar', 'en', 'es', 'de', 'it'];

  // State
  String provider = 'openai';
  String model = 'gpt-4o-mini';
  double temperature = 0.2;

  String defaultSource = 'fr';
  String defaultTarget = 'ar';
  bool jsonMode = true;

  bool dialectEnabled = true;
  final _dialectNameCtl = TextEditingController(text: 'palestinian');

  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _dialectNameCtl.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      final s = await loadUserSettings();
      setState(() {
        provider = s.provider;
        model = s.model;
        temperature = s.temperature;
        defaultSource = s.defaultSource;
        defaultTarget = s.defaultTarget;
        jsonMode = s.jsonMode;
        dialectEnabled = s.dialectEnabled;
        _dialectNameCtl.text = s.dialectName;
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _save() async {
    final dn = _dialectNameCtl.text.trim().isEmpty
        ? 'palestinian'
        : _dialectNameCtl.text.trim();

    setState(() => loading = true);
    try {
      await saveUserSettings(UserSettings(
        provider: provider,
        model: model,
        temperature: temperature,
        defaultSource: defaultSource,
        defaultTarget: defaultTarget,
        jsonMode: jsonMode,
        dialectEnabled: dialectEnabled,
        dialectName: dn,
      ));
      if (mounted) {
        setState(() => loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Settings saved')));
        Navigator.pop(context);
      }
    } catch (e) {
      setState(() => loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  InputDecoration _whiteField(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      contentPadding:
      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final models = modelsByProvider[provider]!;
    if (!models.contains(model)) model = models.first;

    // Loading screen with brand color
    if (loading) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF0093AF),
          title: const Text('Settings', style: TextStyle(color: Colors.white)),
          centerTitle: true,
        ),
        body: const ColoredBox(
          color: Color(0xFF0093AF),
          child: Center(child: CircularProgressIndicator(color: Colors.white)),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0093AF),
        title: const Text('Settings', style: TextStyle(color: Colors.white)),
        centerTitle: true,
      ),
      body: Container(
        width: double.infinity,
        color: const Color(0xFF0093AF),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Provider / Model
                      Text('LLM Provider & Model',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 12),
                      // Provider dropdown (white)
                      InputDecorator(
                        decoration: _whiteField('Provider'),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: provider,
                            isExpanded: true,
                            items: providers
                                .map((p) => DropdownMenuItem(
                              value: p,
                              child: Text(p),
                            ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => provider = v);
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Model dropdown (white)
                      InputDecorator(
                        decoration: _whiteField('Model'),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: model,
                            isExpanded: true,
                            items: models
                                .map((m) => DropdownMenuItem(
                              value: m,
                              child: Text(m),
                            ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => model = v);
                            },
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),
                      Text('Generation Settings',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Text('Temperature'),
                          Expanded(
                            child: Slider(
                              value: temperature,
                              onChanged: (v) =>
                                  setState(() => temperature = v),
                              min: 0,
                              max: 1,
                              divisions: 10,
                              label: temperature.toStringAsFixed(1),
                            ),
                          ),
                        ],
                      ),
                      SwitchListTile(
                        title: const Text('Return JSON output'),
                        value: jsonMode,
                        onChanged: (v) => setState(() => jsonMode = v),
                      ),

                      const Divider(height: 24),

                      Text('Default Languages',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: InputDecorator(
                              decoration: _whiteField('From'),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: defaultSource,
                                  isExpanded: true,
                                  items: langs
                                      .map((l) => DropdownMenuItem(
                                    value: l,
                                    child: Text(l),
                                  ))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => defaultSource = v);
                                    }
                                  },
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: InputDecorator(
                              decoration: _whiteField('To'),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: defaultTarget,
                                  isExpanded: true,
                                  items: langs
                                      .map((l) => DropdownMenuItem(
                                    value: l,
                                    child: Text(l),
                                  ))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => defaultTarget = v);
                                    }
                                  },
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const Divider(height: 24),

                      Text('Dialect',
                          style: Theme.of(context).textTheme.titleMedium),
                      SwitchListTile(
                        title:
                        const Text('Include dialect translation'),
                        subtitle: const Text(
                            'Adds a second output (e.g., Palestinian Arabic)'),
                        value: dialectEnabled,
                        onChanged: (v) => setState(() => dialectEnabled = v),
                      ),
                      TextField(
                        controller: _dialectNameCtl,
                        decoration: _whiteField(
                          'Dialect name',
                          hint: 'e.g., palestinian, egyptian, moroccan',
                        ),
                      ),

                      if (error != null) ...[
                        const SizedBox(height: 12),
                        Text(error!,
                            style:
                            const TextStyle(color: Colors.redAccent)),
                      ],

                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFFC107), // gold
                            foregroundColor: Colors.black,
                            padding:
                            const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _save,
                          child: const Text(
                            'Save',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}