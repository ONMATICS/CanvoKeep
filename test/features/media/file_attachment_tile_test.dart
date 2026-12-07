import 'dart:io';

import 'package:chat_archive/app/providers.dart';
import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/data/storage/private_storage.dart';
import 'package:chat_archive/features/conversation/domain/chat_message.dart';
import 'package:chat_archive/features/conversation/presentation/widgets/attachment_view.dart';
import 'package:chat_archive/features/media/application/external_file_opener.dart';
import 'package:chat_archive/features/media/application/media_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../support/media_fakes.dart';

Future<void> settleRealIo(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('wa_file_tile_test_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  ChatAttachment attachment(String name, MediaKind kind, {bool onDisk = true, String? content}) {
    final relative = p.posix.join('chats', '1', 'media', name);
    if (onDisk) {
      File(p.join(tmp.path, relative))
        ..createSync(recursive: true)
        ..writeAsStringSync(content ?? 'data');
    }
    return ChatAttachment(
      id: 1,
      originalFilename: name,
      kind: kind,
      availability: Availability.available,
      localPath: relative,
      sizeBytes: 4,
    );
  }

  Future<void> pump(WidgetTester tester, ChatAttachment a, FakeExternalOpener opener) {
    return tester.pumpWidget(
      ProviderScope(
        overrides: [
          privateStorageProvider.overrideWithValue(PrivateStorage(tmp)),
          externalFileOpenerProvider.overrideWithValue(opener),
        ],
        child: MaterialApp(home: Scaffold(body: AttachmentView(conversationId: 1, attachment: a))),
      ),
    );
  }

  testWidgets('tapping a PDF hands the resolved private file to the external viewer', (tester) async {
    final opener = FakeExternalOpener();
    await pump(tester, attachment('report.pdf', MediaKind.document), opener);

    await tester.tap(find.text('report.pdf'));
    await tester.pump();

    expect(opener.opened, [p.join(tmp.path, 'chats', '1', 'media', 'report.pdf')]);
  });

  testWidgets('an XLSX document uses the same open action', (tester) async {
    final opener = FakeExternalOpener();
    await pump(tester, attachment('Pef piema details (1).xlsx', MediaKind.document), opener);

    await tester.tap(find.text('Pef piema details (1).xlsx'));
    await tester.pump();

    expect(opener.opened, hasLength(1));
  });

  testWidgets('says so when no app can open the file', (tester) async {
    final opener = FakeExternalOpener(OpenOutcome.noApp);
    await pump(tester, attachment('sheet.xlsx', MediaKind.document), opener);

    await tester.tap(find.text('sheet.xlsx'));
    await tester.pump();

    expect(find.text(openOutcomeMessage(OpenOutcome.noApp)), findsOneWidget);
  });

  testWidgets('a document missing from disk is not handed to the opener', (tester) async {
    final opener = FakeExternalOpener();
    await pump(tester, attachment('gone.pdf', MediaKind.document, onDisk: false), opener);

    await tester.tap(find.text('gone.pdf'));
    await tester.pump();

    expect(opener.opened, isEmpty);
    expect(find.text('This file is missing from app storage.'), findsOneWidget);
  });

  testWidgets('a contact file shows its details instead of opening externally', (tester) async {
    final opener = FakeExternalOpener();
    final vcf = attachment(
      'Infinity Gaming Store.vcf',
      MediaKind.contact,
      content: 'BEGIN:VCARD\nFN:Infinity Gaming Store\nTEL;TYPE=CELL:+92 300 1234567\nEND:VCARD',
    );
    await pump(tester, vcf, opener);

    await tester.tap(find.text('Infinity Gaming Store.vcf'));
    await settleRealIo(tester);

    expect(find.text('Infinity Gaming Store'), findsOneWidget);
    expect(find.text('+92 300 1234567'), findsOneWidget);
    expect(opener.opened, isEmpty);
  });

  testWidgets('an unreadable contact file says so and offers another app', (tester) async {
    final opener = FakeExternalOpener();
    await pump(tester, attachment('broken.vcf', MediaKind.contact, content: 'garbage'), opener);

    await tester.tap(find.text('broken.vcf'));
    await settleRealIo(tester);

    expect(find.text('Contact details can’t be shown for this file.'), findsOneWidget);
    await tester.tap(find.text('Open in another app'));
    await tester.pump();
    expect(opener.opened, hasLength(1));
  });

  testWidgets('a missing video file shows a placeholder instead of a player', (tester) async {
    final opener = FakeExternalOpener();
    await pump(tester, attachment('clip.mp4', MediaKind.video, onDisk: false), opener);

    expect(find.text('File missing from storage'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
  });

  testWidgets('an unsupported video format offers to open elsewhere', (tester) async {
    final opener = FakeExternalOpener();
    await pump(tester, attachment('clip.mkv', MediaKind.video), opener);

    expect(find.textContaining('.mkv playback isn’t supported'), findsOneWidget);

    await tester.tap(find.text('clip.mkv'));
    await tester.pump();
    expect(opener.opened, hasLength(1));
  });
}
