import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../services/local_database.dart';

/// Simple report cache repository. Stores generated report metadata locally
/// so they are visible in offline mode.
class ReportRepository {
  ReportRepository._();
  static final instance = ReportRepository._();

  LocalDatabase get _db => LocalDatabase.instance;
  bool get _hasLocal => _db.isAvailable;

  /// Save report metadata to sync_metadata for quick offline access.
  Future<void> cacheReportList(List<Map<String, dynamic>> reports) async {
    if (!_hasLocal) return;
    await _db.db.insert(
      'sync_metadata',
      {'key': 'cached_reports', 'value': jsonEncode(reports)},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Get cached reports.
  Future<List<Map<String, dynamic>>> getCachedReports() async {
    if (!_hasLocal) return [];
    final rows = await _db.db.query(
      'sync_metadata',
      where: "key = 'cached_reports'",
    );
    if (rows.isEmpty) return [];
    try {
      final list = jsonDecode(rows.first['value'] as String) as List<dynamic>;
      return list.cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }
}

final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  return ReportRepository.instance;
});
