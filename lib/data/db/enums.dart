enum ImportStatus { importing, complete, failed }

enum MessageKind { text, media, system, deleted }

enum Availability { available, missing, omitted }

enum MediaKind {
  image,
  audio,
  video,
  document,
  contact,
  other;

  static const _image = {'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'heif', 'bmp'};
  static const _audio = {'opus', 'mp3', 'm4a', 'aac', 'ogg', 'oga', 'wav', 'amr'};
  static const _video = {'mp4', 'mov', '3gp', 'mkv', 'webm', 'avi', 'm4v'};
  static const _document = {
    'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'csv', 'rtf', 'odt', 'ods',
  };

  static MediaKind fromFilename(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return other;
    final ext = name.substring(dot + 1).toLowerCase();
    if (_image.contains(ext)) return image;
    if (_audio.contains(ext)) return audio;
    if (_video.contains(ext)) return video;
    if (ext == 'vcf') return contact;
    if (_document.contains(ext)) return document;
    return other;
  }
}
