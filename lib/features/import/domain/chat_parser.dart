enum DateOrder { dayFirst, monthFirst }

class ParsedMessage {
  const ParsedMessage({
    required this.seq,
    required this.sentAt,
    required this.body,
    this.sender,
    this.attachmentName,
    this.isSystem = false,
    this.mediaOmitted = false,
  });

  final int seq;
  final DateTime sentAt;
  final String? sender;
  final String body;
  final String? attachmentName;
  final bool isSystem;
  final bool mediaOmitted;

  bool get isEmpty =>
      body.isEmpty && attachmentName == null && !mediaOmitted && !isSystem;
}

class ChatParser {
  const ChatParser({this.dateOrder = DateOrder.monthFirst});

  final DateOrder dateOrder;

  static final _header = RegExp(
    r'^[\u200e\ufeff]*\[?(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{2,4}),?\s+'
    r'(\d{1,2}):(\d{2})(?::(\d{2}))?[\s\u202f]*(?:([AaPp])\.?[Mm]\.?)?'
    r'(?:\]\s*|[\s\u202f]*-\s*)(.*)$',
  );
  static final _fileAttached = RegExp(r'^(.+?) \(file attached\)$');
  static final _angleAttached = RegExp(r'^<attached: (.+)>$');
  static final _omitted = RegExp(r'^<media omitted>$', caseSensitive: false);

  static DateOrder detectDateOrder(Iterable<String> lines, {int limit = 2000}) {
    var seen = 0;
    for (final line in lines) {
      final m = _header.firstMatch(line);
      if (m == null) continue;
      if (int.parse(m.group(1)!) > 12) return DateOrder.dayFirst;
      if (int.parse(m.group(2)!) > 12) return DateOrder.monthFirst;
      if (++seen >= limit) break;
    }
    return DateOrder.monthFirst;
  }

  Iterable<ParsedMessage> parse(Iterable<String> lines) sync* {
    var seq = 0;
    _Draft? draft;
    for (final raw in lines) {
      final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
      final next = _startDraft(line);
      if (next != null) {
        if (draft != null) yield draft.build(seq++);
        draft = next;
      } else if (draft != null) {
        draft.extra.add(line.replaceAll('\u200e', ''));
      }
    }
    if (draft != null) yield draft.build(seq);
  }

  Stream<ParsedMessage> parseStream(Stream<String> lines) async* {
    var seq = 0;
    _Draft? draft;
    await for (final raw in lines) {
      final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
      final next = _startDraft(line);
      if (next != null) {
        if (draft != null) yield draft.build(seq++);
        draft = next;
      } else if (draft != null) {
        draft.extra.add(line.replaceAll('\u200e', ''));
      }
    }
    if (draft != null) yield draft.build(seq);
  }

  static Future<DateOrder> detectDateOrderFromStream(
    Stream<String> lines, {
    int limit = 2000,
  }) async {
    var seen = 0;
    await for (final line in lines) {
      final m = _header.firstMatch(line);
      if (m == null) continue;
      if (int.parse(m.group(1)!) > 12) return DateOrder.dayFirst;
      if (int.parse(m.group(2)!) > 12) return DateOrder.monthFirst;
      if (++seen >= limit) break;
    }
    return DateOrder.monthFirst;
  }

  _Draft? _startDraft(String line) {
    final m = _header.firstMatch(line);
    if (m == null) return null;

    final a = int.parse(m.group(1)!);
    final b = int.parse(m.group(2)!);
    var year = int.parse(m.group(3)!);
    if (year < 100) year += 2000;
    final day = dateOrder == DateOrder.monthFirst ? b : a;
    final month = dateOrder == DateOrder.monthFirst ? a : b;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;

    var hour = int.parse(m.group(4)!);
    final minute = int.parse(m.group(5)!);
    final second = int.tryParse(m.group(6) ?? '') ?? 0;
    final meridiem = m.group(7)?.toLowerCase();
    if (meridiem != null) {
      hour = (hour % 12) + (meridiem == 'p' ? 12 : 0);
    }
    if (hour > 23 || minute > 59 || second > 59) return null;

    final rest = m.group(8)!.replaceAll('\u200e', '');
    String? sender;
    var text = rest;
    final idx = rest.indexOf(': ');
    if (idx > 0) {
      sender = rest.substring(0, idx);
      text = rest.substring(idx + 2);
    } else if (rest.endsWith(':') && rest.length > 1) {
      sender = rest.substring(0, rest.length - 1);
      text = '';
    }

    return _Draft(
      sentAt: DateTime.utc(year, month, day, hour, minute, second),
      sender: sender,
      first: text,
    );
  }
}

class _Draft {
  _Draft({required this.sentAt, required this.sender, required this.first});

  final DateTime sentAt;
  final String? sender;
  final String first;
  final List<String> extra = [];

  ParsedMessage build(int seq) {
    final isSystem = sender == null;
    String? attachment;
    var omitted = false;

    if (!isSystem) {
      final file = ChatParser._fileAttached.firstMatch(first) ??
          ChatParser._angleAttached.firstMatch(first);
      if (file != null) {
        attachment = file.group(1)!.trim();
      } else if (ChatParser._omitted.hasMatch(first.trim())) {
        omitted = true;
      }
    }

    final hasMedia = attachment != null || omitted;
    final lines = hasMedia
        ? extra.where((l) => l.trim() != attachment).toList()
        : [first, ...extra];
    final body = lines.join('\n').trimRight();

    return ParsedMessage(
      seq: seq,
      sentAt: sentAt,
      sender: sender,
      body: body,
      attachmentName: attachment,
      isSystem: isSystem,
      mediaOmitted: omitted,
    );
  }
}
