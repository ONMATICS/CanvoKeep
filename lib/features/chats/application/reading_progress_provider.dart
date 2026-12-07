import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data/repositories/reading_progress_repository.dart';

final readingProgressRepositoryProvider = Provider<ReadingProgressRepository>(
  (ref) => ReadingProgressRepository(ref.watch(appDatabaseProvider)),
);

final readingProgressProvider = StreamProvider<Map<int, double>>(
  (ref) => ref.watch(readingProgressRepositoryProvider).watchAll(),
);
