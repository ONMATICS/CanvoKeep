import 'package:material_ui/material_ui.dart';

import '../../../core/utils/chat_formatters.dart';
import '../application/import_state.dart';
import '../domain/import_models.dart';
import '../domain/import_texts.dart';

class ImportStatusCard extends StatelessWidget {
  const ImportStatusCard({
    super.key,
    required this.state,
    required this.onCancel,
    required this.onDismiss,
    required this.onOpen,
  });

  final ImportUiState state;
  final VoidCallback onCancel;
  final VoidCallback onDismiss;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: state.isRunning ? _running(context) : _finished(context),
    );
  }

  Widget _running(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final stage = state.stage == null ? 'Preparing' : importStageLabel(state.stage!);
    final position = state.total > 1 ? ' · ${state.index} of ${state.total}' : '';

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  state.currentFile ?? 'Importing',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              TextButton(
                onPressed: state.cancelling ? null : onCancel,
                child: Text(state.cancelling ? 'Cancelling…' : 'Cancel'),
              ),
            ],
          ),
          Text('$stage$position', style: secondary),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: state.progress ?? 0),
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              builder: (context, value, _) => LinearProgressIndicator(
                value: state.progress == null ? null : value,
                minHeight: 6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _finished(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final secondary = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final rows = <Widget>[];

    if (state.imported.isNotEmpty) {
      final single = state.imported.length == 1 ? state.imported.first : null;
      final missing = state.imported.fold<int>(0, (sum, c) => sum + c.missingMediaCount);
      final details = [
        if (single != null) '${formatCount(single.messageCount)} messages',
        if (missing > 0) '$missing ${missing == 1 ? 'attachment' : 'attachments'} missing from the ZIP',
      ].join(' · ');

      rows.add(Row(
        children: [
          Icon(Icons.check_circle, size: 20, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  single != null ? 'Imported “${single.title}”' : 'Imported ${state.imported.length} chats',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                if (details.isNotEmpty) Text(details, style: secondary),
              ],
            ),
          ),
          if (single != null)
            TextButton(onPressed: () => onOpen(single.conversationId), child: const Text('Open')),
        ],
      ));
    }

    if (state.wasCancelled) {
      rows.add(Row(
        children: [
          Icon(Icons.info_outline, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 10),
          const Expanded(child: Text('Import cancelled. Remaining files were skipped.')),
        ],
      ));
    }

    for (final failure in state.failures) {
      final openable = failure.code == ImportErrorCode.duplicate && failure.conversationId != null;
      rows.add(Row(
        children: [
          Icon(
            openable ? Icons.info_outline : Icons.error_outline,
            size: 20,
            color: openable ? scheme.onSurfaceVariant : scheme.error,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (failure.fileName.isNotEmpty)
                  Text(
                    failure.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                Text(failure.message, style: secondary),
              ],
            ),
          ),
          if (openable)
            TextButton(onPressed: () => onOpen(failure.conversationId!), child: const Text('Open')),
        ],
      ));
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                rows[i],
              ],
            ],
          ),
        ),
        IconButton(
          tooltip: 'Dismiss',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.close, size: 18),
          onPressed: onDismiss,
        ),
      ],
    );
  }
}
