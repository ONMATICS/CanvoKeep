import 'dart:io';

import 'package:open_filex/open_filex.dart';

enum OpenOutcome { opened, noApp, notFound, denied, failed }

abstract class ExternalFileOpener {
  Future<OpenOutcome> open(File file);
}

class OpenFilexOpener implements ExternalFileOpener {
  const OpenFilexOpener();

  @override
  Future<OpenOutcome> open(File file) async {
    try {
      final result = await OpenFilex.open(file.path);
      switch (result.type) {
        case ResultType.done:
          return OpenOutcome.opened;
        case ResultType.noAppToOpen:
          return OpenOutcome.noApp;
        case ResultType.fileNotFound:
          return OpenOutcome.notFound;
        case ResultType.permissionDenied:
          return OpenOutcome.denied;
        case ResultType.error:
          return OpenOutcome.failed;
      }
    } catch (_) {
      return OpenOutcome.failed;
    }
  }
}

String openOutcomeMessage(OpenOutcome outcome) {
  switch (outcome) {
    case OpenOutcome.opened:
      return '';
    case OpenOutcome.noApp:
      return 'No app on this device can open this file type.';
    case OpenOutcome.notFound:
      return 'This file is missing from app storage.';
    case OpenOutcome.denied:
      return 'Permission to open this file was denied.';
    case OpenOutcome.failed:
      return 'Couldn’t open this file.';
  }
}
