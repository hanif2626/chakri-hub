import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../app_controller.dart';
import '../models/models.dart';

class DocumentsScreen extends StatelessWidget {
  final AppController controller;
  const DocumentsScreen({super.key, required this.controller});

  Future<void> _addDocument(BuildContext context) async {
    String type = DocumentEntry.types.first;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('ডকুমেন্ট যোগ করুন'),
          content: DropdownButtonFormField<String>(
            value: type,
            decoration: const InputDecoration(labelText: 'ধরন'),
            items: DocumentEntry.types
                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                .toList(),
            onChanged: (v) => setState(() => type = v ?? type),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('বাদ দিন')),
            FilledButton(
                onPressed: () => Navigator.pop(context, type),
                child: const Text('ফাইল বাছুন')),
          ],
        ),
      ),
    );
    if (result == null) return;
    final picked = await FilePicker.platform.pickFiles();
    final file = picked?.files.single;
    if (file == null) return;
    await controller.addDocument(DocumentEntry(
      id: 'doc${DateTime.now().millisecondsSinceEpoch}',
      type: result,
      name: file.name,
      path: file.path ?? '',
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ডকুমেন্ট')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          if (controller.documents.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'এখনো কোনো ডকুমেন্ট নেই।\nছবি, স্বাক্ষর, NID ও সার্টিফিকেট এখানে রাখুন — আবেদনের সময় কাজে লাগবে।',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: controller.documents.length,
            itemBuilder: (context, i) {
              final doc = controller.documents[i];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.description),
                  title: Text(doc.type),
                  subtitle: Text(doc.name),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => controller.deleteDocument(doc.id),
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addDocument(context),
        icon: const Icon(Icons.add),
        label: const Text('যোগ করুন'),
      ),
    );
  }
}
