const audioPlaybackExtensions = {'opus', 'ogg', 'oga', 'mp3', 'm4a', 'aac', 'wav'};
const videoPlaybackExtensions = {'mp4', 'mov', 'm4v', '3gp'};

String mediaExtensionOf(String filename) {
  final dot = filename.lastIndexOf('.');
  if (dot < 0 || dot == filename.length - 1) return '';
  return filename.substring(dot + 1).toLowerCase();
}

bool isVoiceNote(String filename) {
  final lower = filename.toLowerCase();
  return lower.startsWith('ptt-') || lower.endsWith('.opus');
}
