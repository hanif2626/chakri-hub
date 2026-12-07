import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../models/models.dart';
import 'admit_screen.dart';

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
          final rows = <({Circular circular, Designation designation})>[];
          for (final circular in controller.circulars) {
            for (final designation in circular.designations) {
              if (controller.isApplied(designation.id)) {
                rows.add((circular: circular, designation: designation));
              }
            }
          }
          rows.sort((a, b) {
            final aDeadline = a.circular.deadline;
            final bDeadline = b.circular.deadline;
            if (aDeadline == null && bDeadline != null) return 1;
            if (aDeadline != null && bDeadline == null) return -1;
            if (aDeadline != null && bDeadline != null) {
              final byDeadline = aDeadline.compareTo(bDeadline);
              if (byDeadline != 0) return byDeadline;
            }
            final byOrg = a.circular.org.compareTo(b.circular.org);
            if (byOrg != 0) return byOrg;
            return a.designation.title.compareTo(b.designation.title);
          });

          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                child: ListTile(
                  leading: const Icon(Icons.track_changes),
                  title: Text('আবেদন করা হয়েছে: ${bnNum(rows.length)}টি পদে'),
                  subtitle: const Text('ট্র্যাকারে শুধু আবেদন করা পদই থাকবে।'),
                ),
              ),
              const SizedBox(height: 8),
              if (rows.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.assignment_outlined,
                          size: 56,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'এখনো কোনো আবেদন ট্র্যাক করা হয়নি।',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'হোম থেকে Apply করে আবেদন শেষে “আবেদন করা হয়েছে” টিক দিলে সেই পদ এখানে আসবে।',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              else
                for (final row in rows)
                  Card(
                    child: Column(
                      children: [
                        SwitchListTile(
                      title: Text(row.designation.title),
                      subtitle: Text(
                        [
                          row.circular.org,
                          if (row.circular.deadline != null)
                            'শেষ তারিখ: ${bnDate(row.circular.deadline)}',
                          if (controller.paymentOf(row.designation.id)
                              case final pay?) ...[
                            pay['paid'] == true
                                ? 'ফি দেওয়া হয়েছে ✓'
                                : 'ফি বাকি আছে',
                            if (pay['userId'] != null)
                              'User ID: ${pay['userId']}',
                            if (pay['password'] != null)
                              'Password: ${pay['password']}',
                          ],
                        ].join('\n'),
                      ),
                          value: true,
                          onChanged: (_) => controller.setApplied(
                              row.designation.id, false),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: FilledButton.icon(
                            onPressed: () {
                              final pay =
                                  controller.paymentOf(row.designation.id);
                              Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => AdmitScreen(
                                  org: row.circular.org,
                                  post: row.designation.title,
                                  applyUrl: row.designation.applyUrl,
                                  userId: pay?['userId']?.toString(),
                                  password: pay?['password']?.toString(),
                                ),
                              ));
                            },
                            icon: const Icon(Icons.badge),
                            label: const Text('অ্যাডমিট কার্ড'),
                            style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(46)),
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
