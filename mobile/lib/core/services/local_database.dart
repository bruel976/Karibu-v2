import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Local SQLite database for offline data persistence.
/// Not available on Flutter Web (path_provider / sqflite unsupported).
class LocalDatabase {
  LocalDatabase._();
  static final instance = LocalDatabase._();

  Database? _db;
  bool _available = false;

  /// Whether the local database is ready for use.
  bool get isAvailable => _available;

  Database get db {
    if (_db == null) throw StateError('LocalDatabase not initialized. Call init() first.');
    return _db!;
  }

  Future<void> init() async {
    if (kIsWeb) return; // sqflite / path_provider not supported on web
    final dir = await getApplicationDocumentsDirectory();
    final path = join(dir.path, 'karibu_offline.db');
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: _onCreate,
    );
    _available = true;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE pointages (
        id TEXT PRIMARY KEY,
        employee_id TEXT NOT NULL,
        employee_name TEXT NOT NULL,
        beneficiary_id TEXT,
        date TEXT NOT NULL,
        localisation TEXT NOT NULL,
        json_data TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        updated_at TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE employees (
        id TEXT PRIMARY KEY,
        nom TEXT NOT NULL,
        prenom TEXT NOT NULL,
        phone TEXT NOT NULL,
        status TEXT NOT NULL,
        json_data TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE beneficiaries (
        id TEXT PRIMARY KEY,
        tenant_id TEXT NOT NULL,
        nom TEXT NOT NULL,
        prenom TEXT NOT NULL,
        telephone TEXT NOT NULL,
        status TEXT NOT NULL,
        json_data TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE pending_operations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entity_type TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload TEXT NOT NULL,
        created_at TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE sync_metadata (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.execute('CREATE INDEX idx_pointages_date ON pointages(date)');
    await db.execute('CREATE INDEX idx_pointages_sync ON pointages(sync_status)');
    await db.execute('CREATE INDEX idx_pending_type ON pending_operations(entity_type)');
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
