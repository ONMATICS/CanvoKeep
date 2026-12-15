import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../domain/import_models.dart';
import '../domain/import_texts.dart';
import 'import_file_validator_web.dart';
import 'import_service.dart';
import 'import_state.dart';

final archivePickerProvider = Provider<WebArchivePicker>(
  (ref) => const WebArchivePicker(),
);

final importControllerProvider =
    NotifierProvider<ImportController, ImportUiState>(ImportController.new);

class WebArchivePicker {
  const WebArchivePicker();

  Future<List<PickedArchive>> pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
      allowMultiple: false,
      withData: true,
      withReadStream: false,
    );
    if (result == null) return const [];
    return [
      for (final file in result.files)
        if (file.bytes != null)
          PickedArchive(path: file.name, name: file.name, bytes: file.bytes!),
    ];
  }

  Future<void> cleanup() async {}
}

class ImportController extends Notifier<ImportUiState> {
  CancelToken? _token;
  bool _picking = false;
  final Stopwatch _clock = Stopwatch()..start();
  int _lastEmitMs = 0;

  @override
  ImportUiState build() {
    ref.onDispose(() => _token?.cancel());
    return const ImportUiState();
  }

  Future<void> pickAndImport() async {
    if (state.isRunning || _picking) return;
    _picking = true;
    final picker = ref.read(archivePickerProvider);
    List<PickedArchive> picked;
    try {
      picked = await picker.pick();
    } catch (_) {
      state = const ImportUiState(
        phase: ImportRunPhase.finished,
        failures: [
          ImportFailureInfo(
            fileName: '',
            code: ImportErrorCode.unknown,
            message: 'Could not open the file picker.',
          ),
        ],
      );
      return;
    } finally {
      _picking = false;
    }
    if (picked.isEmpty) return;
    await importArchives(picked);
  }

  Future<void> importArchives(List<PickedArchive> archives) async {
    if (state.isRunning || archives.isEmpty) return;

    final unique = {for (final archive in archives) archive.path: archive}
        .values
        .toList();
    final token = _token = CancelToken();
    final service = ref.read(importServiceProvider);
    final conversations = ref.read(conversationRepositoryProvider);
    final picker = ref.read(archivePickerProvider);
    final imported = <ImportedChat>[];
    final failures = <ImportFailureInfo>[];

    state = ImportUiState(
      phase: ImportRunPhase.running,
      total: unique.length,
      index: 1,
      currentFile: unique.first.name,
    );

    for (var i = 0; i < unique.length && !token.isCancelled; i++) {
      final archive = unique[i];
      state = state.copyWith(
        index: i + 1,
        currentFile: archive.name,
        stage: null,
        progress: null,
      );

      final invalid = await validateArchiveBytes(archive.name, archive.bytes);
      if (invalid != null) {
        failures.add(
          ImportFailureInfo(
            fileName: archive.name,
            code: ImportErrorCode.corruptArchive,
            message: invalid,
          ),
        );
        continue;
      }

      try {
        final result = await service.importBytes(
          archive.bytes,
          originalName: archive.name.replaceFirst(
            RegExp(r'\.zip$', caseSensitive: false),
            '',
          ),
          onProgress: _onProgress,
          cancel: token,
        );
        final title =
            await conversations.titleOf(result.conversationId) ?? archive.name;
        imported.add(
          ImportedChat(
            conversationId: result.conversationId,
            title: title,
            messageCount: result.messageCount,
            missingMediaCount: result.missingMediaCount,
          ),
        );
      } on ImportException catch (e) {
        if (e.code == ImportErrorCode.cancelled) break;
        failures.add(
          ImportFailureInfo(
            fileName: archive.name,
            code: e.code,
            message: e.message,
            conversationId: e.conversationId,
          ),
        );
      } catch (_) {
        failures.add(
          ImportFailureInfo(
            fileName: archive.name,
            code: ImportErrorCode.unknown,
            message: importErrorText(ImportErrorCode.unknown),
          ),
        );
      }
    }

    await picker.cleanup();
    _token = null;

    final cancelled = token.isCancelled;
    if (cancelled && imported.isEmpty && failures.isEmpty) {
      state = const ImportUiState();
      return;
    }
    state = ImportUiState(
      phase: ImportRunPhase.finished,
      total: unique.length,
      wasCancelled: cancelled,
      imported: imported,
      failures: failures,
    );
  }

  void cancel() {
    if (!state.isRunning || state.cancelling) return;
    _token?.cancel();
    state = state.copyWith(cancelling: true);
  }

  void dismiss() {
    if (state.isRunning) return;
    state = const ImportUiState();
  }

  void _onProgress(ImportProgress progress) {
    final now = _clock.elapsedMilliseconds;
    final stageChanged = progress.phase != state.stage;
    if (!stageChanged && now - _lastEmitMs < 80) return;
    _lastEmitMs = now;
    state = state.copyWith(stage: progress.phase, progress: _overall(progress));
  }

  static double? _overall(ImportProgress progress) {
    final fraction = (progress.fraction ?? 0).clamp(0.0, 1.0);
    switch (progress.phase) {
      case ImportPhase.hashing:
        return null;
      case ImportPhase.extracting:
        return 0.05 + 0.45 * fraction;
      case ImportPhase.parsing:
        return 0.5 + 0.48 * fraction;
      case ImportPhase.finalizing:
        return 0.99;
    }
  }
}

class PickedArchive {
  const PickedArchive({
    required this.path,
    required this.name,
    required this.bytes,
  });

  final String path;
  final String name;
  final Uint8List bytes;
}
