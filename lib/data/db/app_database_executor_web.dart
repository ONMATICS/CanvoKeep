import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';

QueryExecutor openAppDatabase(String supportPath) {
  return LazyDatabase(() async {
    final result = await WasmDatabase.open(
      databaseName: 'canvokeep-archive',
      sqlite3Uri: Uri.parse('sqlite3.wasm'),
      driftWorkerUri: Uri.parse('drift_worker.js'),
    );
    return result.resolvedExecutor;
  });
}
