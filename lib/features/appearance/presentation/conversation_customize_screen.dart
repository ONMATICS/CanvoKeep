import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../conversation/application/conversation_providers.dart';
import '../../settings/application/settings_providers.dart';
import '../application/appearance_providers.dart';
import '../domain/chat_palette.dart';
import '../domain/conversation_appearance.dart';
import 'chat_appearance_preview.dart';

class ConversationCustomizeScreen extends ConsumerStatefulWidget {
  const ConversationCustomizeScreen({super.key, required this.conversationId});

  final int conversationId;

  @override
  ConsumerState<ConversationCustomizeScreen> createState() =>
      _ConversationCustomizeScreenState();
}

class _ConversationCustomizeScreenState
    extends ConsumerState<ConversationCustomizeScreen> {
  ConversationAppearance? _saved;
  ConversationAppearance? _draft;
  late final Future<List<PreviewMessage>> _preview = _loadPreview();

  @override
  void initState() {
    super.initState();
    ref
        .read(conversationAppearanceRepositoryProvider)
        .load(widget.conversationId)
        .then((value) {
          if (mounted) {
            setState(() {
              _saved = value;
              _draft = value;
            });
          }
        });
  }

  Future<List<PreviewMessage>> _loadPreview() async {
    final page = await ref
        .read(messageRepositoryProvider)
        .latest(widget.conversationId, limit: 3);
    final owner = await ref
        .read(conversationDetailsRepositoryProvider)
        .load(widget.conversationId)
        .then((d) => d?.ownerSender);

    final messages = <PreviewMessage>[];
    for (final m in page.items) {
      final text = m.body.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isEmpty) continue;
      final outgoing = owner != null
          ? m.sender == owner
          : messages.length.isOdd;
      messages.add(PreviewMessage(text, outgoing: outgoing));
    }
    if (messages.isNotEmpty) return messages;
    return const [
      PreviewMessage('Incoming message', outgoing: false),
      PreviewMessage('Outgoing message', outgoing: true),
    ];
  }

  bool get _changed => _draft != _saved;

  Future<void> _apply() async {
    final draft = _draft;
    if (draft == null) return;
    await ref
        .read(conversationAppearanceRepositoryProvider)
        .save(widget.conversationId, draft);
    if (!mounted) return;
    setState(() => _saved = draft);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Appearance saved')));
  }

  Future<void> _restoreDefault() async {
    await ref
        .read(conversationAppearanceRepositoryProvider)
        .reset(widget.conversationId);
    if (!mounted) return;
    setState(() {
      _saved = const ConversationAppearance();
      _draft = const ConversationAppearance();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Default appearance restored')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final theme = Theme.of(context);
    final settings = ref.watch(appSettingsProvider);

    if (draft == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Customize chat')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final colors = resolveChatColors(draft, theme.colorScheme);

    return Scaffold(
      appBar: AppBar(title: const Text('Customize chat')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text('Preview', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          FutureBuilder<List<PreviewMessage>>(
            future: _preview,
            builder: (context, snapshot) => ChatAppearancePreview(
              colors: colors,
              shape: settings.bubbleShape,
              textSize: settings.textSize,
              wallpaperAsset: wallpaperAssetForBackground(draft.backgroundId),
              wallpaperOpacity: theme.brightness == Brightness.dark ? 0.16 : 1,
              messages:
                  snapshot.data ?? const [PreviewMessage('…', outgoing: false)],
            ),
          ),
          const SizedBox(height: 24),
          _Section(
            title: 'Background',
            options: chatBackgrounds,
            selectedId: draft.backgroundId,
            brightness: theme.brightness,
            onSelected: (id) =>
                setState(() => _draft = draft.copyWith(backgroundId: id)),
          ),
          _Section(
            title: 'Incoming bubbles',
            options: bubbleColors,
            selectedId: draft.incomingId,
            brightness: theme.brightness,
            onSelected: (id) =>
                setState(() => _draft = draft.copyWith(incomingId: id)),
          ),
          _Section(
            title: 'Outgoing bubbles',
            options: bubbleColors,
            selectedId: draft.outgoingId,
            brightness: theme.brightness,
            onSelected: (id) =>
                setState(() => _draft = draft.copyWith(outgoingId: id)),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              TextButton(
                onPressed: (_saved?.isDefault ?? true) && draft.isDefault
                    ? null
                    : _restoreDefault,
                child: const Text('Restore default'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _changed ? _apply : null,
                child: const Text('Apply'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.options,
    required this.selectedId,
    required this.brightness,
    required this.onSelected,
  });

  final String title;
  final List<PaletteColor> options;
  final String? selectedId;
  final Brightness brightness;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _Swatch(
                label: 'Default',
                selected: selectedId == null,
                color: scheme.surfaceContainerHighest,
                child: title == 'Background'
                    ? ClipOval(
                        child: Image.asset(
                          wallpaperAssetForBackground(null)!,
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                        ),
                      )
                    : Icon(
                        Icons.restart_alt,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                onTap: () => onSelected(null),
              ),
              for (final option in options)
                _Swatch(
                  label: option.label,
                  selected: selectedId == option.id,
                  color: option.forBrightness(brightness),
                  child: option.wallpaperAsset == null
                      ? selectedId == option.id
                            ? Icon(
                                Icons.check,
                                size: 18,
                                color: readableOn(
                                  option.forBrightness(brightness),
                                ),
                              )
                            : null
                      : ClipOval(
                          child: Image.asset(
                            option.wallpaperAsset!,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                          ),
                        ),
                  onTap: () => onSelected(option.id),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
    this.child,
  });

  final String label;
  final bool selected;
  final Color color;
  final Widget? child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      label: label,
      selected: selected,
      button: true,
      child: InkResponse(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2.5 : 1,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
