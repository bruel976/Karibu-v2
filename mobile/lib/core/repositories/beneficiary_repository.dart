import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../api/api_providers.dart';
import '../models/beneficiary.dart';
import '../services/connectivity_service.dart';
import '../services/local_database.dart';

/// Offline-first repository for beneficiaries.
class BeneficiaryRepository {
  BeneficiaryRepository(this._ref);
  final Ref _ref;

  LocalDatabase get _db => LocalDatabase.instance;
  bool get _hasLocal => _db.isAvailable;

  /// Get all beneficiaries from local cache.
  Future<List<Beneficiary>> getLocal() async {
    if (!_hasLocal) return [];
    final rows = await _db.db.query('beneficiaries', orderBy: 'nom ASC');
    return rows.map(_rowToBeneficiary).toList();
  }

  /// Refresh beneficiaries from API and update local cache.
  Future<List<Beneficiary>> refresh() async {
    if (!ConnectivityService.instance.isOnline) {
      return getLocal();
    }
    try {
      final api = await _ref.read(beneficiaryApiProvider.future);
      final beneficiaries = await api.list();
      if (_hasLocal) await _saveAllToLocal(beneficiaries);
      return beneficiaries;
    } catch (_) {
      return getLocal();
    }
  }

  /// Create beneficiary. If offline, queues the operation.
  Future<Beneficiary?> create(Map<String, dynamic> body) async {
    if (ConnectivityService.instance.isOnline) {
      try {
        final api = await _ref.read(beneficiaryApiProvider.future);
        final b = await api.create(body);
        if (_hasLocal) await _saveToLocal(b);
        return b;
      } catch (e) {
        if (_isNetworkError(e) && _hasLocal) {
          await _queueOperation('create', body);
          return null;
        }
        rethrow;
      }
    }

    if (!_hasLocal) return null;
    await _queueOperation('create', body);
    return null;
  }

  /// Update beneficiary. If offline, queues the operation.
  Future<void> update(String id, Map<String, dynamic> body) async {
    if (ConnectivityService.instance.isOnline) {
      try {
        final api = await _ref.read(beneficiaryApiProvider.future);
        await api.update(id, body);
        // Refresh to get the full updated object
        await refresh();
        return;
      } catch (e) {
        if (_isNetworkError(e) && _hasLocal) {
          await _queueOperation('update', {'id': id, ...body});
          await _updateLocalOptimistic(id, body);
          return;
        }
        rethrow;
      }
    }

    if (!_hasLocal) return;
    await _queueOperation('update', {'id': id, ...body});
    await _updateLocalOptimistic(id, body);
  }

  /// Delete beneficiary. If offline, queues the operation.
  Future<void> delete(String id) async {
    if (ConnectivityService.instance.isOnline) {
      try {
        final api = await _ref.read(beneficiaryApiProvider.future);
        await api.delete(id);
        if (_hasLocal) await _db.db.delete('beneficiaries', where: 'id = ?', whereArgs: [id]);
        return;
      } catch (e) {
        if (_isNetworkError(e) && _hasLocal) {
          await _queueOperation('delete', {'id': id});
          await _db.db.delete('beneficiaries', where: 'id = ?', whereArgs: [id]);
          return;
        }
        rethrow;
      }
    }

    if (!_hasLocal) return;
    await _queueOperation('delete', {'id': id});
    await _db.db.delete('beneficiaries', where: 'id = ?', whereArgs: [id]);
  }

  /// Sync all pending beneficiary operations.
  Future<void> syncPending() async {
    if (!_hasLocal || !ConnectivityService.instance.isOnline) return;

    final rows = await _db.db.query(
      'pending_operations',
      where: "entity_type = 'beneficiary'",
      orderBy: 'created_at ASC',
    );

    for (final row in rows) {
      final payload = jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      final operation = row['operation'] as String;
      try {
        final api = await _ref.read(beneficiaryApiProvider.future);
        switch (operation) {
          case 'create':
            await api.create(payload);
            break;
          case 'update':
            final id = payload.remove('id') as String;
            await api.update(id, payload);
            break;
          case 'delete':
            await api.delete(payload['id'] as String);
            break;
        }
        await _db.db.delete('pending_operations', where: 'id = ?', whereArgs: [row['id']]);
      } catch (e) {
        if (!_isNetworkError(e)) {
          final retries = (row['retry_count'] as int?) ?? 0;
          await _db.db.update(
            'pending_operations',
            {'retry_count': retries + 1},
            where: 'id = ?',
            whereArgs: [row['id']],
          );
        }
        break;
      }
    }
  }

  /// Get pending operations count.
  Future<int> getPendingCount() async {
    if (!_hasLocal) return 0;
    final result = await _db.db.rawQuery(
      "SELECT COUNT(*) as cnt FROM pending_operations WHERE entity_type = 'beneficiary'",
    );
    return (result.first['cnt'] as int?) ?? 0;
  }

  // --- Private helpers ---

  Future<void> _saveToLocal(Beneficiary b) async {
    final now = DateTime.now().toIso8601String();
    await _db.db.insert(
      'beneficiaries',
      {
        'id': b.id,
        'tenant_id': b.tenantId,
        'nom': b.nom,
        'prenom': b.prenom,
        'telephone': b.telephone,
        'status': b.status.name,
        'json_data': jsonEncode(_beneficiaryToJson(b)),
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> _saveAllToLocal(List<Beneficiary> beneficiaries) async {
    final batch = _db.db.batch();
    final now = DateTime.now().toIso8601String();
    batch.delete('beneficiaries');
    for (final b in beneficiaries) {
      batch.insert('beneficiaries', {
        'id': b.id,
        'tenant_id': b.tenantId,
        'nom': b.nom,
        'prenom': b.prenom,
        'telephone': b.telephone,
        'status': b.status.name,
        'json_data': jsonEncode(_beneficiaryToJson(b)),
        'updated_at': now,
      });
    }
    await batch.commit(noResult: true);
  }

  Future<void> _updateLocalOptimistic(String id, Map<String, dynamic> patch) async {
    final rows = await _db.db.query('beneficiaries', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return;
    final b = _rowToBeneficiary(rows.first);
    final updated = Beneficiary(
      id: b.id,
      tenantId: b.tenantId,
      nom: (patch['nom'] as String?) ?? b.nom,
      prenom: (patch['prenom'] as String?) ?? b.prenom,
      telephone: (patch['telephone'] as String?) ?? b.telephone,
      adresse: (patch['adresse'] as String?) ?? b.adresse,
      notes: (patch['notes'] as String?) ?? b.notes,
      signatureReference: b.signatureReference,
      status: patch['status'] == 'inactif' ? BeneficiaryStatus.inactif : b.status,
    );
    await _saveToLocal(updated);
  }

  Future<void> _queueOperation(String operation, Map<String, dynamic> payload) async {
    await _db.db.insert('pending_operations', {
      'entity_type': 'beneficiary',
      'operation': operation,
      'payload': jsonEncode(payload),
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Beneficiary _rowToBeneficiary(Map<String, dynamic> row) {
    final json = jsonDecode(row['json_data'] as String) as Map<String, dynamic>;
    return _jsonToBeneficiary(json);
  }

  static Map<String, dynamic> _beneficiaryToJson(Beneficiary b) {
    return {
      'id': b.id,
      'tenantId': b.tenantId,
      'nom': b.nom,
      'prenom': b.prenom,
      'telephone': b.telephone,
      'adresse': b.adresse,
      'notes': b.notes,
      'signatureReference': b.signatureReference,
      'status': b.status.name,
    };
  }

  static Beneficiary _jsonToBeneficiary(Map<String, dynamic> j) {
    return Beneficiary(
      id: (j['id'] as String?) ?? '',
      tenantId: (j['tenantId'] as String?) ?? '',
      nom: (j['nom'] as String?) ?? '',
      prenom: (j['prenom'] as String?) ?? '',
      telephone: (j['telephone'] as String?) ?? '',
      adresse: (j['adresse'] as String?) ?? '',
      notes: (j['notes'] as String?) ?? '',
      signatureReference: j['signatureReference'] as String?,
      status: (j['status'] as String?) == 'inactif'
          ? BeneficiaryStatus.inactif
          : BeneficiaryStatus.actif,
    );
  }

  static bool _isNetworkError(Object e) {
    final msg = e.toString().toLowerCase();
    return msg.contains('socketexception') ||
        msg.contains('handshakeexception') ||
        msg.contains('connection refused') ||
        msg.contains('connection reset') ||
        msg.contains('network is unreachable') ||
        msg.contains('timeout');
  }
}

final beneficiaryRepositoryProvider = Provider<BeneficiaryRepository>((ref) {
  return BeneficiaryRepository(ref);
});
