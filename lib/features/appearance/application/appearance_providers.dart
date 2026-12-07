import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data/repositories/conversation_appearance_repository.dart';
import '../domain/conversation_appearance.dart';

final conversationAppearanceRepositoryProvider =
    Provider<ConversationAppearanceRepository>(
      (ref) => ConversationAppearanceRepository(ref.watch(appDatabaseProvider)),
    );

final conversationAppearanceProvider = StreamProvider.autoDispose
    .family<ConversationAppearance, int>(
      (ref, conversationId) => ref
          .watch(conversationAppearanceRepositoryProvider)
          .watch(conversationId),
    );
