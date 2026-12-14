import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'import_state.dart';

final importControllerProvider =
    NotifierProvider<ImportController, ImportUiState>(ImportController.new);

class ImportController extends Notifier<ImportUiState> {
  @override
  ImportUiState build() => const ImportUiState();

  Future<void> pickAndImport() async {}

  Future<void> importArchives(List<PickedArchive> archives) async {}

  void cancel() {}

  void dismiss() {}
}

class PickedArchive {
  const PickedArchive({required this.path, required this.name});

  final String path;
  final String name;
}
