import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';

class ResponsePage extends StatelessWidget {
  final String docId; // Firestore doc id in vocab_entries
  const ResponsePage({super.key, required this.docId});

  @override
  Widget build(BuildContext context) {
    final ref = FirebaseFirestore.instance.collection('vocab_entries').doc(docId);

    return StreamBuilder<DocumentSnapshot>(
      stream: ref.snapshots(),
      builder: (_, snap) {
        if (!snap.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (!snap.data!.exists) {
          return const Scaffold(
            body: Center(child: Text('Entry not found')),
          );
        }

        final m = snap.data!.data()! as Map<String, dynamic>;

        final text = (m['text'] ?? '') as String;
        final msa = (m['translation'] ?? '') as String;
        final dialect = (m['dialect'] as Map?) ?? const {};
        final dialectName = (dialect['name'] ?? '') as String;
        final dialectText = (dialect['text'] ?? '') as String;
        final notes = (((m['translationJson'] ?? const {}) as Map)['notes'] ?? '') as String? ?? '';
        final source = (m['sourceLang'] ?? 'fr') as String;
        final target = (m['targetLang'] ?? 'ar') as String;
        final provider = (m['provider'] ?? '') as String;
        final model = (m['model'] ?? '') as String;
        final isLearned = (m['isLearned'] ?? false) as bool;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: const Color(0xFF0093AF),
            title: const Text('Résultat', style: TextStyle(color: Colors.white)),
            centerTitle: true,
            actions: [
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline, color: Colors.white),
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: const Text('Delete?'),
                      content: Text('Delete "$text"?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Delete', style: TextStyle(color: Colors.red)),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true) {
                    await ref.delete();
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
              IconButton(
                tooltip: 'Copier MSA',
                icon: const Icon(Icons.copy, color: Colors.white),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: msa));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Copié (MSA)')),
                    );
                  }
                },
              ),
              IconButton(
                tooltip: 'Partager',
                icon: const Icon(Icons.ios_share, color: Colors.white),
                onPressed: () async {
                  final buf = StringBuffer()
                    ..writeln('“$text” ($source → $target)')
                    ..writeln('MSA: $msa');
                  if (dialectText.isNotEmpty) {
                    buf.writeln('$dialectName: $dialectText');
                  }
                  if (notes.trim().isNotEmpty) {
                    buf.writeln('Notes: $notes');
                  }
                  await Clipboard.setData(ClipboardData(text: buf.toString()));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Texte copié pour partage')),
                    );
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
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header card
                      Card(
                        elevation: 2,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Source ($source) → Cible ($target)',
                                  style: Theme.of(context).textTheme.labelMedium),
                              const SizedBox(height: 8),
                              Text(
                                '"$text"',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Chip(label: Text(provider)),
                                  const SizedBox(width: 8),
                                  Chip(label: Text(model)),
                                  const Spacer(),
                                  // Learned toggle
                                  FilterChip(
                                    selected: isLearned,
                                    label: Text(isLearned ? 'Appris' : 'À apprendre'),
                                    onSelected: (v) {
                                      ref.update({
                                        'isLearned': v,
                                        'updatedAt': FieldValue.serverTimestamp(),
                                      });
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // MSA block
                      Text('Arabe standard (MSA)',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: Colors.white70)),
                      const SizedBox(height: 8),
                      SelectableText(
                        msa,
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(
                          fontSize: 30,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      // Dialect
                      if (dialectText.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        Text('Dialecte : ${dialectName.isEmpty ? '—' : dialectName}',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(color: Colors.white70)),
                        const SizedBox(height: 8),
                        SelectableText(
                          dialectText,
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(
                            fontSize: 28,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],

                      // Notes
                      if (notes.trim().isNotEmpty) ...[
                        const SizedBox(height: 24),
                        Text('Notes',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(color: Colors.white70)),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            notes,
                            style: const TextStyle(color: Colors.white),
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