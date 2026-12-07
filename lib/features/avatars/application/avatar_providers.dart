import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data/repositories/avatar_repository.dart';
import 'avatar_service.dart';

final avatarRepositoryProvider = Provider<AvatarRepository>(
  (ref) => AvatarRepository(ref.watch(appDatabaseProvider)),
);

final avatarRefsProvider = StreamProvider<Map<int, String?>>(
  (ref) => ref.watch(avatarRepositoryProvider).watchAll(),
);

final avatarImageProcessorProvider = Provider<AvatarImageProcessor>(
  (ref) => const UiAvatarImageProcessor(),
);

final avatarImagePickerProvider = Provider<AvatarImagePicker>(
  (ref) => const FilePickerAvatarImagePicker(),
);

final avatarServiceProvider = Provider<AvatarService>(
  (ref) => AvatarService(
    storage: ref.watch(privateStorageProvider),
    repository: ref.watch(avatarRepositoryProvider),
    processor: ref.watch(avatarImageProcessorProvider),
  ),
);
