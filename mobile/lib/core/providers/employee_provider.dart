import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/employee.dart';
import '../repositories/employee_repository.dart';

/// Tenant employees for the admin views. Now backed by the offline-first
/// EmployeeRepository for local cache + API sync.
class EmployeesController extends AsyncNotifier<List<Employee>> {
  @override
  Future<List<Employee>> build() async {
    final repo = ref.read(employeeRepositoryProvider);
    return repo.refresh();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(employeeRepositoryProvider);
      return repo.refresh();
    });
  }

  Future<void> add({
    required String nom,
    required String prenom,
    required String phone,
    String? email,
    String role = 'employee',
    Map<String, dynamic>? paie,
  }) async {
    final repo = ref.read(employeeRepositoryProvider);
    await repo.create(
        nom: nom, prenom: prenom, phone: phone, email: email, role: role, paie: paie);
    await refresh();
  }

  Future<void> toggleStatus(String id) async {
    final current = state.value ?? const [];
    final emp = current.firstWhere((e) => e.id == id, orElse: () => current.first);
    final newStatus = emp.status == EmployeeStatus.actif ? 'inactif' : 'actif';
    final repo = ref.read(employeeRepositoryProvider);
    await repo.update(id, {'status': newStatus});
    await refresh();
  }

  Future<void> remove(String id) async {
    final repo = ref.read(employeeRepositoryProvider);
    await repo.delete(id);
    await refresh();
  }

  Future<void> updateInfo(
    String id, {
    String? nom,
    String? prenom,
    String? phone,
    String? email,
    String? role,
    Map<String, dynamic>? paie,
  }) async {
    final patch = <String, dynamic>{
      if (nom != null) 'nom': nom,
      if (prenom != null) 'prenom': prenom,
      if (phone != null) 'telephone': phone,
      if (email != null) 'email': email,
      if (role != null) 'role': role,
      if (paie != null && paie.isNotEmpty) 'paie': paie,
    };
    if (patch.isEmpty) return;
    final repo = ref.read(employeeRepositoryProvider);
    await repo.update(id, patch);
    await refresh();
  }
}

final employeesProvider =
    AsyncNotifierProvider<EmployeesController, List<Employee>>(
        EmployeesController.new);
