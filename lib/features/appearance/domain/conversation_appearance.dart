import 'dart:convert';

import 'chat_palette.dart';

const _backgroundKey = 'background';
const _incomingKey = 'incoming';
const _outgoingKey = 'outgoing';

const _keep = Object();

class ConversationAppearance {
  const ConversationAppearance({
    this.backgroundId,
    this.incomingId,
    this.outgoingId,
  });

  final String? backgroundId;
  final String? incomingId;
  final String? outgoingId;

  bool get isDefault =>
      backgroundId == null && incomingId == null && outgoingId == null;

  ConversationAppearance copyWith({
    Object? backgroundId = _keep,
    Object? incomingId = _keep,
    Object? outgoingId = _keep,
  }) {
    return ConversationAppearance(
      backgroundId: identical(backgroundId, _keep)
          ? this.backgroundId
          : backgroundId as String?,
      incomingId: identical(incomingId, _keep)
          ? this.incomingId
          : incomingId as String?,
      outgoingId: identical(outgoingId, _keep)
          ? this.outgoingId
          : outgoingId as String?,
    );
  }

  factory ConversationAppearance.fromThemeJson(String? json) {
    final map = decodeThemeJson(json);
    final background = map[_backgroundKey];
    final incoming = map[_incomingKey];
    final outgoing = map[_outgoingKey];
    return ConversationAppearance(
      backgroundId: backgroundById(background is String ? background : null)
          ?.id,
      incomingId: bubbleColorById(incoming is String ? incoming : null)?.id,
      outgoingId: bubbleColorById(outgoing is String ? outgoing : null)?.id,
    );
  }

  Map<String, Object?> applyTo(Map<String, Object?> existing) {
    final result = Map<String, Object?>.from(existing)
      ..remove(_backgroundKey)
      ..remove(_incomingKey)
      ..remove(_outgoingKey);
    if (backgroundId != null) result[_backgroundKey] = backgroundId;
    if (incomingId != null) result[_incomingKey] = incomingId;
    if (outgoingId != null) result[_outgoingKey] = outgoingId;
    return result;
  }

  @override
  bool operator ==(Object other) =>
      other is ConversationAppearance &&
      other.backgroundId == backgroundId &&
      other.incomingId == incomingId &&
      other.outgoingId == outgoingId;

  @override
  int get hashCode => Object.hash(backgroundId, incomingId, outgoingId);
}

Map<String, Object?> decodeThemeJson(String? json) {
  if (json == null || json.isEmpty) return {};
  try {
    final decoded = jsonDecode(json);
    if (decoded is Map) return Map<String, Object?>.from(decoded);
  } on FormatException {
    return {};
  }
  return {};
}
