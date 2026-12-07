import 'dart:io';

import 'package:chat_archive/app/providers.dart';
import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/data/storage/private_storage.dart';
import 'package:chat_archive/features/conversation/domain/chat_message.dart';
import 'package:chat_archive/features/conversation/presentation/widgets/attachment_view.dart';
import 'package:chat_archive/features/media/application/media_providers.dart';
import 'package:chat_archive/features/media/presentation/audio_message_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../support/media_fakes.dart';

void main() {
  late Directory tmp;
  late FakeAudioBackend backend;
  var backendsCreated = 0;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('wa_audio_widget_test_');
    backend = FakeAudioBackend();
    backendsCreated = 0;
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  ChatAttachment audio(int id, String name, {bool onDisk = true, MediaKind kind = MediaKind.audio}) {
    final relative = p.posix.join('chats', '1', 'media', name);
    if (onDisk) {
      File(p.join(tmp.path, relative))
        ..createSync(recursive: true)
        ..writeAsBytesSync(List.filled(2048, 1));
    }
    return ChatAttachment(
      id: id,
      originalFilename: name,
      kind: kind,
      availability: Availability.available,
      localPath: relative,
      sizeBytes: 2048,
    );
  }

  Widget host(List<ChatAttachment> attachments) {
    return ProviderScope(
      overrides: [
        privateStorageProvider.overrideWithValue(PrivateStorage(tmp)),
        audioBackendFactoryProvider.overrideWithValue(() {
          backendsCreated++;
          return backend;
        }),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              for (final a in attachments) AttachmentView(conversationId: 1, attachment: a),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('shows a voice-message UI for WhatsApp voice notes', (tester) async {
    await tester.pumpWidget(host([audio(1, 'PTT-20260702-WA0000.opus')]));

    expect(find.text(voiceMessageLabel), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    expect(find.text('PTT-20260702-WA0000.opus'), findsNothing);
    expect(backendsCreated, 0);
  });

  testWidgets('shows the filename and size for regular audio files', (tester) async {
    await tester.pumpWidget(host([audio(1, 'AUD-20260702-WA0001.mp3')]));

    expect(find.text('AUD-20260702-WA0001.mp3'), findsOneWidget);
    expect(find.text('2.0 KB'), findsOneWidget);
  });

  testWidgets('tapping play opens the resolved file and shows progress', (tester) async {
    await tester.pumpWidget(host([audio(1, 'PTT-1.opus')]));

    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    await tester.pump();
    backend.emitPosition(const Duration(seconds: 3));
    await tester.pump();

    expect(backend.log, contains('open:${p.join(tmp.path, 'chats', '1', 'media', 'PTT-1.opus')}'));
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    expect(find.text('0:03 / 0:10'), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);
  });

  testWidgets('the speed chip cycles playback speed', (tester) async {
    await tester.pumpWidget(host([audio(1, 'PTT-1.opus')]));
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('1x'));
    await tester.pump();
    expect(find.text('1.5x'), findsOneWidget);

    await tester.tap(find.text('1.5x'));
    await tester.pump();
    expect(find.text('2x'), findsOneWidget);
  });

  testWidgets('starting a second message returns the first to its idle state', (tester) async {
    await tester.pumpWidget(host([audio(1, 'PTT-1.opus'), audio(2, 'PTT-2.opus')]));

    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await tester.pump();
    await tester.pump();
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await tester.pump();
    await tester.pump();

    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    expect(backendsCreated, 1);
    expect(
      backend.log.where((e) => e.startsWith('open:')),
      [
        'open:${p.join(tmp.path, 'chats', '1', 'media', 'PTT-1.opus')}',
        'open:${p.join(tmp.path, 'chats', '1', 'media', 'PTT-2.opus')}',
      ],
    );
  });

  testWidgets('a file missing from storage shows a placeholder and never plays', (tester) async {
    await tester.pumpWidget(host([audio(1, 'PTT-1.opus', onDisk: false)]));

    expect(find.text(mediaFileMissingLabel), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    expect(backendsCreated, 0);
  });

  testWidgets('an unsupported audio format offers to open elsewhere', (tester) async {
    await tester.pumpWidget(host([audio(1, 'voice.amr')]));

    expect(find.text('voice.amr'), findsOneWidget);
    expect(find.textContaining('.amr playback isn’t supported'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
  });

  testWidgets('a playback failure shows an error state', (tester) async {
    backend.openError = StateError('bad file');
    await tester.pumpWidget(host([audio(1, 'PTT-1.opus')]));

    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    await tester.pump();

    expect(find.text(audioErrorLabel), findsOneWidget);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
  });

  testWidgets('removing the conversation releases the audio player', (tester) async {
    await tester.pumpWidget(host([audio(1, 'PTT-1.opus')]));
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    await tester.pump();
    expect(backend.disposed, isFalse);

    await tester.pumpWidget(const SizedBox());

    expect(backend.disposed, isTrue);
  });
}
