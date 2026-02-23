// lib/vocab_list_page.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'vocab_export.dart'; // <-- make sure you created this file (PDF code)
import 'response_page.dart';

class VocabListPage extends StatefulWidget {
  const VocabListPage({super.key});
  @override
  State<VocabListPage> createState() => _VocabListPageState();
}

class _VocabListPageState extends State<VocabListPage> {
  final searchCtl = TextEditingController();

  // ✅ selection + cache of currently visible docs
  final Set<String> selected = <String>{};
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _cachedDocs = [];

  @override
  void dispose() {
    searchCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final q = searchCtl.text.trim().toLowerCase();

    // Base: only this user’s docs
    Query<Map<String, dynamic>> base = FirebaseFirestore.instance
        .collection('vocab_entries')
        .where('userId', isEqualTo: uid);

    // If searching, use prefix query on textLower; else show newest first
    final Query<Map<String, dynamic>> query = q.isEmpty
        ? base.orderBy('createdAt', descending: true).limit(200)
        : base
        .orderBy('textLower')
        .startAt([q])
        .endAt(['$q\uf8ff'])
        .limit(200);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0093AF),
        title: const Text('My Vocabulary', style: TextStyle(color: Colors.white)),
        centerTitle: true,
        actions: [
          // Export selected to PDF
          IconButton(
            icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
            tooltip: 'Export selected',
            onPressed: selected.isEmpty ? null : _exportSelectedToPdf,
          ),
          // Select all visible
          IconButton(
            icon: const Icon(Icons.select_all, color: Colors.white),
            tooltip: 'Select all visible',
            onPressed: _cachedDocs.isEmpty
                ? null
                : () {
              setState(() {
                for (final d in _cachedDocs) {
                  selected.add(d.id);
                }
              });
            },
          ),
          // Clear selection
          IconButton(
            icon: const Icon(Icons.clear_all, color: Colors.white),
            tooltip: 'Clear selection',
            onPressed: selected.isEmpty
                ? null
                : () => setState(() => selected.clear()),
          ),
        ],
      ),
      body: Column(
        children: [
          // (Optional) show your UID to debug mismatched userId
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('UID: $uid',
                  style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ),
          ),

          // Search bar
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: searchCtl,
              decoration: InputDecoration(
                hintText: 'Search (prefix) e.g. bon…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: searchCtl.text.isEmpty
                    ? null
                    : IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    searchCtl.clear();
                    setState(() {});
                  },
                ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),

          const Divider(height: 1),

          // Results
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: query.snapshots(),
              builder: (_, snap) {
                if (snap.hasError) {
                  // Surface Firestore errors (e.g. "needs index" link)
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: SingleChildScrollView(
                      child: Text(
                        'Firestore error:\n${snap.error}',
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  );
                }
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (!snap.hasData || snap.data!.docs.isEmpty) {
                  return const Center(child: Text('No results'));
                }

                final docs = snap.data!.docs;
                // Cache visible docs for “Select all visible”
                _cachedDocs = docs;

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${docs.length} result(s) — selected: ${selected.length}',
                          style: const TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView.separated(
                        itemCount: docs.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final d = docs[i];
                          final m = d.data();
                          final text = (m['text'] ?? '') as String;
                          final translation = (m['translation'] ?? '') as String;
                          final src = (m['sourceLang'] ?? '').toString();
                          final dst = (m['targetLang'] ?? '').toString();
                          final learned = m['isLearned'] == true;
                          final isChecked = selected.contains(d.id);

                          return Dismissible(
                            key: ValueKey(d.id),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              color: Colors.red,
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              child: const Icon(Icons.delete, color: Colors.white),
                            ),
                            confirmDismiss: (_) async {
                              return await showDialog<bool>(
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
                            },
                            onDismissed: (_) {
                              selected.remove(d.id);
                              d.reference.delete();
                            },
                            child: ListTile(
                              leading: Checkbox(
                                value: isChecked,
                                activeColor: const Color(0xFF0093AF),
                                onChanged: (v) {
                                  setState(() {
                                    if (v == true) {
                                      selected.add(d.id);
                                    } else {
                                      selected.remove(d.id);
                                    }
                                  });
                                },
                              ),
                              title: Text(
                                text,
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text('$translation   •   $src → $dst'),
                              trailing: learned
                                  ? const Icon(Icons.check_circle, color: Color(0xFF0093AF))
                                  : const Icon(Icons.radio_button_unchecked, color: Colors.black26),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ResponsePage(docId: d.id),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Export the selected IDs to PDF (handles Firestore whereIn 10-ID limit)
  Future<void> _exportSelectedToPdf() async {
    if (selected.isEmpty) return;

    final ids = selected.toList();
    final chunks = <List<String>>[];
    for (var i = 0; i < ids.length; i += 10) {
      chunks.add(ids.sublist(i, i + 10 > ids.length ? ids.length : i + 10));
    }

    final List<QueryDocumentSnapshot<Map<String, dynamic>>> all = [];
    for (final chunk in chunks) {
      final qs = await FirebaseFirestore.instance
          .collection('vocab_entries')
          .where(FieldPath.documentId, whereIn: chunk)
          .get();
      all.addAll(qs.docs);
    }

    // Call your PDF helper
    await exportToPdf(all);
  }
}