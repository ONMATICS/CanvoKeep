import 'dart:io';

import 'package:chat_archive/features/media/domain/vcard_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses a typical vCard 3.0 contact', () {
    final contacts = parseVCards('''
BEGIN:VCARD
VERSION:3.0
N:Khan;Ali;;;
FN:Ali Khan
ORG:Onmatics;Engineering
TITLE:Developer
TEL;TYPE=CELL:+92 300 1234567
TEL;TYPE=WORK,VOICE:+92 61 1234567
EMAIL;TYPE=INTERNET:ali@example.com
END:VCARD
''');

    expect(contacts, hasLength(1));
    final c = contacts.single;
    expect(c.name, 'Ali Khan');
    expect(c.organization, 'Onmatics, Engineering');
    expect(c.title, 'Developer');
    expect(c.phones.map((p) => (p.label, p.value)), [('Cell', '+92 300 1234567'), ('Work', '+92 61 1234567')]);
    expect(c.emails.single.value, 'ali@example.com');
  });

  test('WhatsApp style cards with grouped properties', () {
    final contacts = parseVCards(
      'BEGIN:VCARD\r\nVERSION:3.0\r\nN:;Infinity Gaming Store;;;\r\nFN:Infinity Gaming Store\r\n'
      'TEL;type=CELL;type=VOICE;waid=923001234567:+92 300 1234567\r\n'
      'item1.TEL:+92 21 111\r\nEND:VCARD\r\n',
    );

    expect(contacts.single.name, 'Infinity Gaming Store');
    expect(contacts.single.phones, hasLength(2));
    expect(contacts.single.phones.first.label, 'Cell');
  });

  test('falls back to the structured name, then the first phone', () {
    final named = parseVCards('BEGIN:VCARD\nN:Doe;Jane;;;\nEND:VCARD');
    final unnamed = parseVCards('BEGIN:VCARD\nTEL:+1 555 0100\nEND:VCARD');

    expect(named.single.name, 'Jane Doe');
    expect(unnamed.single.name, '+1 555 0100');
  });

  test('unfolds continuation lines', () {
    final contacts = parseVCards('BEGIN:VCARD\nFN:A very long\n  name continues\nEND:VCARD');

    expect(contacts.single.name, 'A very long name continues');
  });

  test('decodes quoted-printable UTF-8 names', () {
    final contacts = parseVCards(
      'BEGIN:VCARD\nFN;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:=D8=B9=D9=84=D9=8A\nEND:VCARD',
    );

    expect(contacts.single.name, 'علي');
  });

  test('joins quoted-printable soft line breaks', () {
    final contacts = parseVCards(
      'BEGIN:VCARD\nFN;ENCODING=QUOTED-PRINTABLE:=D8=B9=\n=D9=84=D9=8A\nEND:VCARD',
    );

    expect(contacts.single.name, 'علي');
  });

  test('reads several contacts from one file', () {
    final contacts = parseVCards(
      'BEGIN:VCARD\nFN:One\nEND:VCARD\nBEGIN:VCARD\nFN:Two\nEND:VCARD',
    );

    expect(contacts.map((c) => c.name), ['One', 'Two']);
  });

  test('garbage and empty input yield no contacts', () {
    expect(parseVCards(''), isEmpty);
    expect(parseVCards('not a vcard at all'), isEmpty);
    expect(parseVCards('BEGIN:VCARD\nEND:VCARD'), isEmpty);
    expect(parseVCards('FN:Outside a card'), isEmpty);
  });

  test('caps the number of cards, values and string lengths', () {
    final many = List.generate(80, (i) => 'BEGIN:VCARD\nFN:C$i\nEND:VCARD').join('\n');
    final phones = 'BEGIN:VCARD\nFN:P\n${List.generate(40, (i) => 'TEL:$i').join('\n')}\nEND:VCARD';
    final long = 'BEGIN:VCARD\nFN:${'x' * 1000}\nEND:VCARD';

    expect(parseVCards(many), hasLength(50));
    expect(parseVCards(phones).single.phones, hasLength(20));
    expect(parseVCards(long).single.name.length, 300);
  });

  test('readVCardFile reads a real file and ignores a BOM', () async {
    final dir = Directory.systemTemp.createTempSync('wa_vcf_test_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/c.vcf')..writeAsStringSync('\uFEFFBEGIN:VCARD\nFN:Sam\nEND:VCARD');

    final contacts = await readVCardFile(file);

    expect(contacts.single.name, 'Sam');
  });
}
