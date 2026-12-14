import '../../../data/repositories/import_repository.dart';
import '../../../data/storage/private_storage.dart';
import '../domain/import_models.dart';

class CancelToken {
  bool get isCancelled => false;

  void cancel() {}
}

class ImportService {
  ImportService({
    required ImportRepository repository,
    required PrivateStorage storage,
  });

  Future<void> recoverInterrupted() async {}

  Future<ImportResult> import(
    String zipPath, {
    void Function(ImportProgress progress)? onProgress,
    CancelToken? cancel,
  }) async {
    throw const ImportException(
      ImportErrorCode.unknown,
      'ZIP import is not available on Web yet.',
    );
  }
}
