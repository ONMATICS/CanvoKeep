import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/wasm.dart';
import 'package:drift/wasm.dart';

import '../core/theme/accent_palette.dart';
import '../core/theme/app_theme.dart';

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  String _proof = 'Running compatibility proof...';

  @override
  void initState() {
    super.initState();
    _runProof();
  }

  Future<void> _runProof() async {
    try {
      final sqlite3 = await WasmSqlite3.loadFromUrl(
        Uri.parse('sqlite3.wasm'),
      );
      sqlite3.registerVirtualFileSystem(
        InMemoryFileSystem(name: 'canvokeep-proof'),
        makeDefault: true,
      );
      final db = sqlite3.openInMemory();
      db.execute('CREATE TABLE messages(id INTEGER PRIMARY KEY, body TEXT NOT NULL)');
      db.execute('''CREATE VIRTUAL TABLE messages_fts USING fts5(
        body, content='messages', content_rowid='id',
        tokenize='unicode61 remove_diacritics 2')''');
      db.execute('''CREATE TRIGGER messages_ai AFTER INSERT ON messages BEGIN
        INSERT INTO messages_fts(rowid, body) VALUES (new.id, new.body);
      END''');
      db.execute('''CREATE TRIGGER messages_ad AFTER DELETE ON messages BEGIN
        INSERT INTO messages_fts(messages_fts, rowid, body) VALUES ('delete', old.id, old.body);
      END''');
      db.execute('''CREATE TRIGGER messages_au AFTER UPDATE OF body ON messages BEGIN
        INSERT INTO messages_fts(messages_fts, rowid, body) VALUES ('delete', old.id, old.body);
        INSERT INTO messages_fts(rowid, body) VALUES (new.id, new.body);
      END''');
      db.execute("INSERT INTO messages(id, body) VALUES (1, 'Project Atlas')");
      db.execute("INSERT INTO messages(id, body) VALUES (2, 'Lunch with Maya')");
      final count = db.select(
        "SELECT COUNT(*) AS c FROM messages_fts WHERE messages_fts MATCH 'Atla*'",
      ).first['c'];
      db.close();

      final fileSystem = await IndexedDbFileSystem.open(
        dbName: 'canvokeep-proof-persistence',
      );
      sqlite3.registerVirtualFileSystem(fileSystem, makeDefault: true);
      var persistentDb = sqlite3.open('/canvokeep-proof.sqlite');
      persistentDb.execute(
        'CREATE TABLE IF NOT EXISTS messages(id INTEGER PRIMARY KEY, body TEXT NOT NULL)',
      );
      persistentDb.execute(
        "INSERT OR REPLACE INTO messages(id, body) VALUES (99, 'Persistent sample')",
      );
      persistentDb.close();
      persistentDb = sqlite3.open('/canvokeep-proof.sqlite');
      final persistentCount = persistentDb.select(
        "SELECT COUNT(*) AS c FROM messages WHERE id = 99",
      ).first['c'];
      persistentDb.close();

      final driftResult = await WasmDatabase.open(
        databaseName: 'canvokeep-archive-proof',
        sqlite3Uri: Uri.parse('sqlite3.wasm'),
        driftWorkerUri: Uri.parse('drift_worker.js'),
      );
      await driftResult.resolvedExecutor.close();

      if (mounted) {
        setState(() {
          _proof =
              'PASS: SQLite WASM ${sqlite3.version}; FTS5 MATCH result=$count; '
              'IndexedDB reopen result=$persistentCount; '
              'Drift storage=${driftResult.chosenImplementation.name}';
        });
      }
    } catch (error, stackTrace) {
      if (mounted) {
        setState(() {
          _proof = 'FAIL: $error\n$stackTrace';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Canvokeep',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(seedColor: accentById(defaultAccentId).seed),
      darkTheme: AppTheme.dark(seedColor: accentById(defaultAccentId).seed),
      home: Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Canvokeep Web compatibility spike'),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_proof, textAlign: TextAlign.center),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
