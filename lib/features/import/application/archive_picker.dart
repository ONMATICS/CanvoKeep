import 'package:file_picker/file_picker.dart';

class PickedArchive {
  const PickedArchive({required this.path, required this.name});

  final String path;
  final String name;
}

abstract class ArchivePicker {
  Future<List<PickedArchive>> pick();

  Future<void> cleanup();
}

class FilePickerArchivePicker implements ArchivePicker {
  const FilePickerArchivePicker();

  @override
  Future<List<PickedArchive>> pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
      allowMultiple: true,
      withData: false,
    );
    if (result == null) return const [];
    return [
      for (final file in result.files)
        if (file.path != null) PickedArchive(path: file.path!, name: file.name),
    ];
  }

  @override
  Future<void> cleanup() async {
    try {
      await FilePicker.platform.clearTemporaryFiles();
    } catch (_) {}
  }
}
