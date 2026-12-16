import 'backup.dart';
import 'package:material_ui/material_ui.dart';
import 'shift_tools.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('Profile',style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w600,letterSpacing:-0.8)),
      const SizedBox(height:18),
      const Applications(settings:true),
      const SizedBox(height:16),
      const BackupPanel(),
    ],
  );
}
