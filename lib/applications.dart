import 'package:material_ui/material_ui.dart';



List sentJobs(dynamic account) =>
    (account['jobs'] as List).where((j) => j['status'] == 'Sent').toList()
      ..sort(
        (a, b) =>
            (b['sentAt'] as int? ?? 0).compareTo(a['sentAt'] as int? ?? 0),
      );

class SentApplications extends StatelessWidget {
  const SentApplications({super.key, required this.account});
  final dynamic account;
  @override
  Widget build(BuildContext context) {
    final jobs = sentJobs(account);
    return Scaffold(
      appBar: AppBar(title: Text('Sent applications (${jobs.length})')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SelectableText(
              account['email'],
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (jobs.isEmpty) const Text('No applications sent yet.'),
            for (final job in jobs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  (job['company'] ?? '').toString().trim().isEmpty
                      ? job['to']
                      : job['company'],
                ),
                subtitle: Text("${job['to']}\n${job['subject']}"),
                isThreeLine: true,
                trailing: (job['sentAt'] ?? 0) > 0
                    ? Text(
                        MaterialLocalizations.of(context).formatShortDate(
                          DateTime.fromMillisecondsSinceEpoch(job['sentAt']),
                        ),
                      )
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}
