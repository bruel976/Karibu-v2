import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../api/api_providers.dart';
import '../models/employee.dart';
import '../services/connectivity_service.dart';
import '../services/local_database.dart';

/// Offline-first repository for employees.
class EmployeeRepository {
  EmployeeRepository(this._ref);
  final Ref _ref;

  LocalDatabase get _db => LocalDatabase.instance;
  bool get _hasLocal => _db.isAvailable;

  /// Get all employees from local cache.
  Future<List<Employee>> getLocal() async {
    if (!_hasLocal) return [];
    final rows = await _db.db.query('employees', orderBy: 'nom ASC');
    return rows.map(_rowToEmployee).toList();
  }

  /// Refresh employees from API and update local cache.
  /// Falls back to local cache if offline.
  Future<List<Employee>> refresh() async {
    if (!ConnectivityService.instance.isOnline) {
      return getLocal();
    }
    try {
      final api = await _ref.read(adminApiProvider.future);
      final employees = await api.listEmployees();
      if (_hasLocal) await _saveAllToLocal(employees);
      return employees;
    } catch (_) {
      return getLocal();
    }
  }

  /// Create employee. If offline, queues the operation.
  Future<Employee?> create({
    required String nom,
    required String prenom,
    required String phone,
    String? email,
    String role = 'employee',
    Map<String, dynamic>? paie,
  }) async {
    final payload = {
      'nom': nom,
      'prenom': prenom,
      'telephone': phone,
      if (email != null) 'email': email,
      'role': role,
      if (paie != null && paie.isNotEmpty) 'paie': paie,
    };

    if (ConnectivityService.instance.isOnline) {
      try {
        final api = await _ref.read(adminApiProvider.future);
        final emp = await api.createEmployee(
          nom: nom,
          prenom: prenom,
          telephone: phone,
          email: email,
          role: role,
          paie: paie,
        );
        if (_hasLocal) await _saveToLocal(emp);
        return emp;
      } catch (e) {
        if (_isNetworkError(e) && _hasLocal) {
          await _queueOperation('create', payload);
          return null;
        }
        rethrow;
      }
    }

    if (!_hasLocal) return null;
    await _queueOperation('create', payload);
    return null;
  }

  /// Update employee. If offline, queues the operation.
  Future<void> update(String id, Map<String, dynamic> patch) async {
    if (ConnectivityService.instance.isOnline) {
      try {
        final api = await _ref.read(adminApiProvider.future);
        final emp = await api.updateEmployee(id, patch);
        if (_hasLocal) await _saveToLocal(emp);
        return;
      } catch (e) {
        if (_isNetworkError(e) && _hasLocal) {
          await _queueOperation('update', {'id': id, ...patch});
          await _updateLocalOptimistic(id, patch);
          return;
        }
        rethrow;
      }
    }

    if (!_hasLocal) return;
    await _queueOperation('update', {'id': id, ...patch});
    await _updateLocalOptimistic(id, patch);
  }

  /// Delete employee. If offline, queues the operation.
  Future<void> delete(String id) async {
    if (ConnectivityService.instance.isOnline) {
      try {
        final api = await _ref.read(adminApiProvider.future);
        await api.deleteEmployee(id);
        if (_hasLocal) await _db.db.delete('employees', where: 'id = ?', whereArgs: [id]);
        return;
      } catch (e) {
        if (_isNetworkError(e) && _hasLocal) {
          await _queueOperation('delete', {'id': id});
          await _db.db.delete('employees', where: 'id = ?', whereArgs: [id]);
          return;
        }
        rethrow;
      }
    }

    if (!_hasLocal) return;
    await _queueOperation('delete', {'id': id});
    await _db.db.delete('employees', where: 'id = ?', whereArgs: [id]);
  }

  /// Sync all pending employee operations.
  Future<void> syncPending() async {
    if (!_hasLocal || !ConnectivityService.instance.isOnline) return;

    final rows = await _db.db.query(
      'pending_operations',
      where: "entity_type = 'employee'",
      orderBy: 'created_at ASC',
    );

    for (final row in rows) {
      final payload = jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      final operation = row['operation'] as String;
      try {
        final api = await _ref.read(adminApiProvider.future);
        switch (operation) {
          case 'create':
            await api.createEmployee(
              nom: payload['nom'] as String,
              prenom: payload['prenom'] as String,
              telephone: payload['telephone'] as String,
              email: payload['email'] as String?,
              role: (payload['role'] as String?) ?? 'employee',
              paie: (payload['paie'] as Map?)?.cast<String, dynamic>(),
            );
            break;
          case 'update':
            final id = payload.remove('id') as String;
            await api.updateEmployee(id, payload);
            break;
          case 'delete':
            await api.deleteEmployee(payload['id'] as String);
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
      "SELECT COUNT(*) as cnt FROM pending_operations WHERE entity_type = 'employee'",
    );
    return (result.first['cnt'] as int?) ?? 0;
  }

  // --- Private helpers ---

  Future<void> _saveToLocal(Employee emp) async {
    final now = DateTime.now().toIso8601String();
    await _db.db.insert(
      'employees',
      {
        'id': emp.id,
        'nom': emp.nom,
        'prenom': emp.prenom,
        'phone': emp.phone,
        'status': emp.status.name,
        'json_data': jsonEncode(_employeeToJson(emp)),
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> _saveAllToLocal(List<Employee> employees) async {
    final batch = _db.db.batch();
    final now = DateTime.now().toIso8601String();
    // Clear old data for full refresh
    batch.delete('employees');
    for (final emp in employees) {
      batch.insert('employees', {
        'id': emp.id,
        'nom': emp.nom,
        'prenom': emp.prenom,
        'phone': emp.phone,
        'status': emp.status.name,
        'json_data': jsonEncode(_employeeToJson(emp)),
        'updated_at': now,
      });
    }
    await batch.commit(noResult: true);
  }

  Future<void> _updateLocalOptimistic(String id, Map<String, dynamic> patch) async {
    final rows = await _db.db.query('employees', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return;
    final emp = _rowToEmployee(rows.first);
    final updated = emp.copyWith(
      nom: patch['nom'] as String?,
      prenom: patch['prenom'] as String?,
      phone: patch['telephone'] as String?,
      email: patch['email'] as String?,
      role: patch['role'] as String?,
      status: patch['status'] == 'inactif' ? EmployeeStatus.inactif : null,
      paie: EmployeePaie.fromJson(patch['paie']),
    );
    await _saveToLocal(updated);
  }

  Future<void> _queueOperation(String operation, Map<String, dynamic> payload) async {
    await _db.db.insert('pending_operations', {
      'entity_type': 'employee',
      'operation': operation,
      'payload': jsonEncode(payload),
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Employee _rowToEmployee(Map<String, dynamic> row) {
    final json = jsonDecode(row['json_data'] as String) as Map<String, dynamic>;
    return _jsonToEmployee(json);
  }

  static Map<String, dynamic> _employeeToJson(Employee e) {
    return {
      'id': e.id,
      'nom': e.nom,
      'prenom': e.prenom,
      'phone': e.phone,
      'email': e.email,
      'role': e.role,
      'status': e.status.name,
      'heuresMois': e.heuresMois,
      'dernierPointage': e.dernierPointage,
      'paie': e.paie?.toJson(),
      'beneficiaireToday': e.beneficiaireToday,
      'addresseToday': e.addresseToday,
      'addresseLat': e.addresseLat,
      'addresseLng': e.addresseLng,
    };
  }

  static Employee _jsonToEmployee(Map<String, dynamic> j) {
    return Employee(
      id: (j['id'] as String?) ?? '',
      nom: (j['nom'] as String?) ?? '',
      prenom: (j['prenom'] as String?) ?? '',
      phone: (j['phone'] as String?) ?? '',
      email: (j['email'] as String?) ?? '',
      role: (j['role'] as String?) ?? 'employee',
      status: (j['status'] as String?) == 'inactif' ? EmployeeStatus.inactif : EmployeeStatus.actif,
      heuresMois: (j['heuresMois'] as num?)?.toInt(),
      dernierPointage: (j['dernierPointage'] as String?) ?? '',
      paie: EmployeePaie.fromJson(j['paie']),
      beneficiaireToday: (j['beneficiaireToday'] as String?) ?? '',
      addresseToday: (j['addresseToday'] as String?) ?? '',
      addresseLat: (j['addresseLat'] as num?)?.toDouble() ?? 0,
      addresseLng: (j['addresseLng'] as num?)?.toDouble() ?? 0,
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

final employeeRepositoryProvider = Provider<EmployeeRepository>((ref) {
  return EmployeeRepository(ref);
});
