import 'import_models.dart';

String importErrorText(ImportErrorCode code) {
  switch (code) {
    case ImportErrorCode.fileNotFound:
      return 'The file could not be found.';
    case ImportErrorCode.corruptArchive:
      return 'This ZIP file looks damaged. Try exporting the chat again.';
    case ImportErrorCode.unsafePath:
      return 'This archive contains unsafe file paths and was rejected.';
    case ImportErrorCode.noChatFile:
      return 'No WhatsApp chat (.txt) file was found in this ZIP.';
    case ImportErrorCode.noMessages:
      return 'No messages could be read from this chat.';
    case ImportErrorCode.archiveTooLarge:
      return 'This archive is too large to import.';
    case ImportErrorCode.duplicate:
      return 'This chat has already been imported.';
    case ImportErrorCode.cancelled:
      return 'Import cancelled.';
    case ImportErrorCode.storage:
      return 'Could not save the chat. Check that your device has free storage.';
    case ImportErrorCode.unknown:
      return 'The import failed unexpectedly.';
  }
}

String importStageLabel(ImportPhase phase) {
  switch (phase) {
    case ImportPhase.hashing:
      return 'Checking archive';
    case ImportPhase.extracting:
      return 'Copying files';
    case ImportPhase.parsing:
      return 'Reading messages';
    case ImportPhase.finalizing:
      return 'Finishing up';
  }
}
