import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

String mediaMimeType(String filename) {
  final extension = filename.contains('.')
      ? filename.substring(filename.lastIndexOf('.') + 1).toLowerCase()
      : '';
  switch (extension) {
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'png':
      return 'image/png';
    case 'webp':
      return 'image/webp';
    case 'gif':
      return 'image/gif';
    case 'mp4':
    case 'm4v':
      return 'video/mp4';
    case 'mov':
      return 'video/quicktime';
    case '3gp':
      return 'video/3gpp';
    case 'opus':
      return 'audio/ogg';
    case 'oga':
    case 'ogg':
      return 'audio/ogg';
    case 'mp3':
      return 'audio/mpeg';
    case 'm4a':
      return 'audio/mp4';
    case 'aac':
      return 'audio/aac';
    case 'wav':
      return 'audio/wav';
    case 'pdf':
      return 'application/pdf';
    case 'txt':
      return 'text/plain';
    case 'doc':
      return 'application/msword';
    case 'docx':
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    case 'xls':
      return 'application/vnd.ms-excel';
    case 'xlsx':
      return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    case 'ppt':
      return 'application/vnd.ms-powerpoint';
    case 'pptx':
      return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
    case 'zip':
      return 'application/zip';
    default:
      return 'application/octet-stream';
  }
}

String createMediaObjectUrl(List<int> bytes, String filename) {
  final blob = web.Blob(
    [Uint8List.fromList(bytes).toJS].toJS,
    web.BlobPropertyBag(type: mediaMimeType(filename)),
  );
  return web.URL.createObjectURL(blob);
}

void revokeMediaObjectUrl(String? url) {
  if (url != null && url.isNotEmpty) {
    web.URL.revokeObjectURL(url);
  }
}

String safeDownloadFilename(String filename) {
  final base = filename.replaceAll(RegExp(r'[\\\\/:*?"<>|]'), '_').trim();
  if (base.isEmpty) return 'attachment';
  return base.length <= 180 ? base : base.substring(0, 180);
}

void downloadMediaObjectUrl(String url, String filename) {
  final anchor = web.HTMLAnchorElement();
  anchor.href = url;
  anchor.download = safeDownloadFilename(filename);
  anchor.rel = 'noopener';
  anchor.click();
}
