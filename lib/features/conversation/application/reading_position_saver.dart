import 'dart:async';

typedef PositionWriter = Future<void> Function(int conversationId, int messageId);

class ReadingPositionSaver {
  ReadingPositionSaver({
    required this.conversationId,
    required this._write,
    this.debounce = const Duration(seconds: 1),
  });

  final int conversationId;
  final Duration debounce;
  final PositionWriter _write;

  int? _pending;
  int? _saved;
  Timer? _timer;

  void update(int messageId) {
    _pending = messageId;
    _timer?.cancel();
    _timer = Timer(debounce, flush);
  }

  Future<void> flush() async {
    _timer?.cancel();
    final id = _pending;
    _pending = null;
    if (id == null || id == _saved) return;
    try {
      await _write(conversationId, id);
      _saved = id;
    } catch (_) {}
  }

  void dispose() {
    _timer?.cancel();
    flush();
  }
}
