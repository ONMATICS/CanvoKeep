import 'package:material_ui/material_ui.dart';

class SecuritySettingsSection extends StatelessWidget {
  const SecuritySettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            'Security & privacy',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        const ListTile(
          leading: Icon(Icons.lock_outline),
          title: Text('App lock unavailable'),
          subtitle: Text(
            'Browser storage does not provide Android Keystore or iOS '
            'Keychain-level protection. App lock is available in the native app.',
          ),
        ),
      ],
    );
  }
}
