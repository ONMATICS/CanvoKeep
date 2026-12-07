import '../domain/import_models.dart';

enum ImportRunPhase { idle, running, finished }

class ImportedChat {
  const ImportedChat({
    required this.conversationId,
    required this.title,
    required this.messageCount,
    required this.missingMediaCount,
  });

  final int conversationId;
  final String title;
  final int messageCount;
  final int missingMediaCount;
}

class ImportFailureInfo {
  const ImportFailureInfo({
    required this.fileName,
    required this.code,
    required this.message,
    this.conversationId,
  });

  final String fileName;
  final ImportErrorCode code;
  final String message;
  final int? conversationId;
}

const _keep = Object();

class ImportUiState {
  const ImportUiState({
    this.phase = ImportRunPhase.idle,
    this.currentFile,
    this.index = 0,
    this.total = 0,
    this.stage,
    this.progress,
    this.cancelling = false,
    this.wasCancelled = false,
    this.imported = const [],
    this.failures = const [],
  });

  final ImportRunPhase phase;
  final String? currentFile;
  final int index;
  final int total;
  final ImportPhase? stage;
  final double? progress;
  final bool cancelling;
  final bool wasCancelled;
  final List<ImportedChat> imported;
  final List<ImportFailureInfo> failures;

  bool get isRunning => phase == ImportRunPhase.running;

  ImportUiState copyWith({
    ImportRunPhase? phase,
    String? currentFile,
    int? index,
    int? total,
    Object? stage = _keep,
    Object? progress = _keep,
    bool? cancelling,
    bool? wasCancelled,
    List<ImportedChat>? imported,
    List<ImportFailureInfo>? failures,
  }) {
    return ImportUiState(
      phase: phase ?? this.phase,
      currentFile: currentFile ?? this.currentFile,
      index: index ?? this.index,
      total: total ?? this.total,
      stage: identical(stage, _keep) ? this.stage : stage as ImportPhase?,
      progress: identical(progress, _keep) ? this.progress : progress as double?,
      cancelling: cancelling ?? this.cancelling,
      wasCancelled: wasCancelled ?? this.wasCancelled,
      imported: imported ?? this.imported,
      failures: failures ?? this.failures,
    );
  }
}
