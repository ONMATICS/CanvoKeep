import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/accent_palette.dart';
import '../../appearance/domain/chat_palette.dart';
import '../../appearance/domain/conversation_appearance.dart';
import '../../appearance/presentation/chat_appearance_preview.dart';
import '../application/settings_providers.dart';
import '../domain/app_settings.dart';
import '../../security/presentation/security_settings_section.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _updateSetting(BuildContext context, Future<void> update) async {
    try {
      await update;
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save this setting.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = resolveChatColors(const ConversationAppearance(), scheme);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          const SecuritySettingsSection(),
          const _Header('Theme'),
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: ThemeMode.system,
                icon: Icon(Icons.brightness_auto),
                label: Text('System'),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                icon: Icon(Icons.light_mode_outlined),
                label: Text('Light'),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                icon: Icon(Icons.dark_mode_outlined),
                label: Text('Dark'),
              ),
            ],
            selected: {settings.themeMode},
            onSelectionChanged: (value) =>
                _updateSetting(context, notifier.setThemeMode(value.first)),
          ),
          const SizedBox(height: 24),
          const _Header('Accent colour'),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              for (final option in accentOptions)
                Semantics(
                  label: option.label,
                  selected: settings.accentId == option.id,
                  button: true,
                  child: InkResponse(
                    onTap: () =>
                        _updateSetting(context, notifier.setAccent(option.id)),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: option.seed,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: settings.accentId == option.id
                              ? scheme.onSurface
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: settings.accentId == option.id
                          ? const Icon(Icons.check, color: Colors.white)
                          : null,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          const _Header('Message bubbles'),
          Text('Shape', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          SegmentedButton<BubbleShape>(
            showSelectedIcon: false,
            segments: [
              for (final shape in BubbleShape.values)
                ButtonSegment(value: shape, label: Text(shape.label)),
            ],
            selected: {settings.bubbleShape},
            onSelectionChanged: (value) =>
                _updateSetting(context, notifier.setBubbleShape(value.first)),
          ),
          const SizedBox(height: 16),
          Text('Text size', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          SegmentedButton<MessageTextSize>(
            showSelectedIcon: false,
            segments: [
              for (final size in MessageTextSize.values)
                ButtonSegment(value: size, label: Text(size.label)),
            ],
            selected: {settings.textSize},
            onSelectionChanged: (value) =>
                _updateSetting(context, notifier.setTextSize(value.first)),
          ),
          const SizedBox(height: 16),
          ChatAppearancePreview(
            colors: colors,
            shape: settings.bubbleShape,
            textSize: settings.textSize,
            messages: const [
              PreviewMessage(
                'How a message you receive looks',
                outgoing: false,
              ),
              PreviewMessage('And one you sent', outgoing: true),
            ],
          ),
          const SizedBox(height: 32),
          Row(
            children: [
              Icon(
                Icons.lock_outline,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Your chats and settings stay on this device.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}
