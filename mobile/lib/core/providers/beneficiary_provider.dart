import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/beneficiary.dart';
import '../repositories/beneficiary_repository.dart';

/// Beneficiaries controller backed by the offline-first BeneficiaryRepository.
class BeneficiariesController extends AsyncNotifier<List<Beneficiary>> {
  @override
  Future<List<Beneficiary>> build() async {
    final repo = ref.read(beneficiaryRepositoryProvider);
    return repo.refresh();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(beneficiaryRepositoryProvider);
      return repo.refresh();
    });
  }

  Future<Beneficiary?> create(Map<String, dynamic> body) async {
    final repo = ref.read(beneficiaryRepositoryProvider);
    final b = await repo.create(body);
    await refresh();
    return b;
  }

  Future<void> updateBeneficiary(String id, Map<String, dynamic> body) async {
    final repo = ref.read(beneficiaryRepositoryProvider);
    await repo.update(id, body);
    await refresh();
  }

  Future<void> remove(String id) async {
    final repo = ref.read(beneficiaryRepositoryProvider);
    await repo.delete(id);
    await refresh();
  }
}

final beneficiariesProvider =
    AsyncNotifierProvider<BeneficiariesController, List<Beneficiary>>(
        BeneficiariesController.new);
