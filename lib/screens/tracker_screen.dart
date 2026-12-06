import 'package:flutter/material.dart';
import '../app_controller.dart';

class TrackerScreen extends StatelessWidget {
  final AppController controller;
  const TrackerScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('আবেদন ট্র্যাকার')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final rows = <({String org, String title, String id})>[];
          for (final c in controller.circulars) {
            for (final d in c.designations) {
              rows.add((org: c.org, title: d.title, id: d.id));
            }
          }
          if (rows.isEmpty) {
            return const Center(child: Text('এখনো কোনো পদ নেই।'));
          }
          final appliedCount =
              rows.where((r) => controller.isApplied(r.id)).length;
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                child: ListTile(
                  leading: const Icon(Icons.track_changes),
                  title: Text(
                      'আবেদন করা হয়েছে: ${bnNum(appliedCount)}টি পদে'),
                  subtitle:
                      Text('মোট পদ: ${bnNum(rows.length)}টি'),
                ),
              ),
              const SizedBox(height: 8),
              for (final r in rows)
                Card(
                  child: SwitchListTile(
                    title: Text(r.title),
                    subtitle: Text(r.org),
                    value: controller.isApplied(r.id),
                    onChanged: (v) => controller.setApplied(r.id, v),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
