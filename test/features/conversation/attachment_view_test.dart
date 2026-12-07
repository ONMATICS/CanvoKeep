import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_archive/app/providers.dart';
import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/data/storage/private_storage.dart';
import 'package:chat_archive/features/conversation/domain/chat_message.dart';
import 'package:chat_archive/features/conversation/presentation/widgets/attachment_view.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('wa_attachment_test_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> pump(WidgetTester tester, ChatAttachment attachment) {
    return tester.pumpWidget(
      ProviderScope(
        overrides: [privateStorageProvider.overrideWithValue(PrivateStorage(tmp))],
        child: MaterialApp(
          home: Scaffold(body: AttachmentView(conversationId: 1, attachment: attachment)),
        ),
      ),
    );
  }

  ChatAttachment attachment({
    required Availability availability,
    String name = 'file.bin',
    MediaKind kind = MediaKind.other,
    String? path,
    int? size,
  }) {
    return ChatAttachment(
      id: 1,
      originalFilename: name,
      kind: kind,
      availability: availability,
      localPath: path,
      sizeBytes: size,
    );
  }

  testWidgets('shows a placeholder for a missing attachment', (tester) async {
    await pump(tester, attachment(availability: Availability.missing, name: 'IMG-1.jpg', kind: MediaKind.image));

    expect(find.text(attachmentMissingLabel), findsOneWidget);
    expect(find.text('IMG-1.jpg'), findsOneWidget);
  });

  testWidgets('shows a placeholder for omitted media', (tester) async {
    await pump(tester, attachment(availability: Availability.omitted, name: ''));

    expect(find.text(attachmentOmittedLabel), findsOneWidget);
  });

  testWidgets('shows an unavailable placeholder for an invalid media path', (tester) async {
    await pump(
      tester,
      attachment(
        availability: Availability.available,
        name: 'evil.jpg',
        kind: MediaKind.image,
        path: '../../etc/passwd',
      ),
    );

    expect(find.text(attachmentUnavailableLabel), findsOneWidget);
  });

  testWidgets('shows an unavailable placeholder when no path was stored', (tester) async {
    await pump(tester, attachment(availability: Availability.available, name: 'a.jpg', kind: MediaKind.image));

    expect(find.text(attachmentUnavailableLabel), findsOneWidget);
  });

  testWidgets('renders a generic file tile for documents', (tester) async {
    final file = File(p.join(tmp.path, 'report.pdf'))..writeAsBytesSync([1, 2, 3]);
    await pump(
      tester,
      attachment(
        availability: Availability.available,
        name: 'report.pdf',
        kind: MediaKind.document,
        path: p.basename(file.path),
        size: 2048,
      ),
    );

    expect(find.text('report.pdf'), findsOneWidget);
    expect(find.text('Document · 2.0 KB'), findsOneWidget);
  });
}
