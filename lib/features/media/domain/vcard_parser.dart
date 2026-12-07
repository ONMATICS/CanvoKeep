import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

const _maxCards = 50;
const _maxValues = 20;
const _maxLength = 300;
const _maxFileBytes = 512 * 1024;

class VCardEntry {
  const VCardEntry(this.label, this.value);

  final String label;
  final String value;
}

class VCardContact {
  const VCardContact({
    required this.name,
    this.organization,
    this.title,
    this.phones = const [],
    this.emails = const [],
  });

  final String name;
  final String? organization;
  final String? title;
  final List<VCardEntry> phones;
  final List<VCardEntry> emails;
}

Future<List<VCardContact>> readVCardFile(
  File file, {
  int maxBytes = _maxFileBytes,
}) => Isolate.run(() => _readVCardPath(file.path, maxBytes));

List<VCardContact> _readVCardPath(String path, int maxBytes) {
  final file = File(path);
  final length = file.lengthSync();
  final end = math.min(length, maxBytes);
  final input = file.openSync();
  late final List<int> bytes;
  try {
    bytes = input.readSync(end);
  } finally {
    input.closeSync();
  }
  var text = utf8.decode(bytes, allowMalformed: true);
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  return parseVCards(text);
}

List<VCardContact> parseVCards(String text) {
  final contacts = <VCardContact>[];
  var inCard = false;
  String? formattedName;
  String? structuredName;
  String? organization;
  String? title;
  var phones = <VCardEntry>[];
  var emails = <VCardEntry>[];

  void reset() {
    formattedName = null;
    structuredName = null;
    organization = null;
    title = null;
    phones = <VCardEntry>[];
    emails = <VCardEntry>[];
  }

  for (final line in _unfold(text)) {
    final trimmed = line.trim().toUpperCase();
    if (trimmed == 'BEGIN:VCARD') {
      reset();
      inCard = true;
      continue;
    }
    if (trimmed == 'END:VCARD') {
      if (inCard) {
        final name = formattedName ??
            structuredName ??
            (phones.isNotEmpty ? phones.first.value : null) ??
            (emails.isNotEmpty ? emails.first.value : null);
        if (name != null && name.isNotEmpty) {
          contacts.add(VCardContact(
            name: name,
            organization: organization,
            title: title,
            phones: phones,
            emails: emails,
          ));
        }
        if (contacts.length >= _maxCards) break;
      }
      inCard = false;
      continue;
    }
    if (!inCard) continue;

    final colon = line.indexOf(':');
    if (colon <= 0) continue;
    final head = line.substring(0, colon).split(';');
    var value = line.substring(colon + 1);

    var property = head.first.toUpperCase();
    final dot = property.lastIndexOf('.');
    if (dot >= 0) property = property.substring(dot + 1);
    final params = head.skip(1).map((p) => p.toUpperCase()).toList();
    if (params.any((p) => p.contains('QUOTED-PRINTABLE'))) {
      value = _decodeQuotedPrintable(value);
    }

    switch (property) {
      case 'FN':
        formattedName = _clean(value);
      case 'N':
        final parts = value.split(';').map(_clean).where((p) => p.isNotEmpty).toList();
        if (parts.length >= 2) {
          structuredName = [parts[1], parts[0]].join(' ');
        } else if (parts.isNotEmpty) {
          structuredName = parts.first;
        }
      case 'ORG':
        final org = value.split(';').map(_clean).where((p) => p.isNotEmpty).join(', ');
        if (org.isNotEmpty) organization = org;
      case 'TITLE':
        final t = _clean(value);
        if (t.isNotEmpty) title = t;
      case 'TEL':
        final number = _clean(value);
        if (number.isNotEmpty && phones.length < _maxValues) {
          phones.add(VCardEntry(_label(params, 'Phone'), number));
        }
      case 'EMAIL':
        final address = _clean(value);
        if (address.isNotEmpty && emails.length < _maxValues) {
          emails.add(VCardEntry(_label(params, 'Email'), address));
        }
    }
  }
  return contacts;
}

List<String> _unfold(String text) {
  final raw = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  final unfolded = <String>[];
  for (final line in raw) {
    if (line.isNotEmpty && (line.startsWith(' ') || line.startsWith('\t')) && unfolded.isNotEmpty) {
      unfolded[unfolded.length - 1] += line.substring(1);
    } else {
      unfolded.add(line);
    }
  }

  final merged = <String>[];
  for (var i = 0; i < unfolded.length; i++) {
    var line = unfolded[i];
    while (line.endsWith('=') && line.toUpperCase().contains('QUOTED-PRINTABLE') && i + 1 < unfolded.length) {
      line = line.substring(0, line.length - 1) + unfolded[++i];
    }
    merged.add(line);
  }
  return merged;
}

String _decodeQuotedPrintable(String input) {
  final bytes = <int>[];
  var i = 0;
  while (i < input.length) {
    final char = input[i];
    if (char == '=' && i + 2 < input.length) {
      final byte = int.tryParse(input.substring(i + 1, i + 3), radix: 16);
      if (byte != null) {
        bytes.add(byte);
        i += 3;
        continue;
      }
    }
    bytes.addAll(utf8.encode(char));
    i++;
  }
  return utf8.decode(bytes, allowMalformed: true);
}

String _label(List<String> params, String fallback) {
  const known = {'CELL', 'MOBILE', 'WORK', 'HOME', 'FAX', 'VOICE', 'MAIN', 'PREF'};
  for (final raw in params) {
    final value = raw.startsWith('TYPE=') ? raw.substring(5) : raw;
    for (final token in value.split(',')) {
      if (known.contains(token) && token != 'VOICE' && token != 'PREF') {
        return token[0] + token.substring(1).toLowerCase();
      }
    }
  }
  return fallback;
}

String _clean(String value) {
  var result = value
      .replaceAll(r'\n', ' ')
      .replaceAll(r'\N', ' ')
      .replaceAll(r'\,', ',')
      .replaceAll(r'\;', ';')
      .replaceAll(r'\\', r'\')
      .trim();
  if (result.length > _maxLength) result = result.substring(0, _maxLength);
  return result;
}
