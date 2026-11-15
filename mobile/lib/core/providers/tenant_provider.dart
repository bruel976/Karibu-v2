import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/admin_api.dart';
import '../api/api_client.dart';
import '../models/tenant.dart';

final superAdminApiProvider = FutureProvider<SuperAdminApi>((ref) async {
  final client = await ApiClient.create();
  return SuperAdminApi(client);
});

class TenantsController extends AsyncNotifier<List<Tenant>> {
  @override
  Future<List<Tenant>> build() async {
    final api = await ref.read(superAdminApiProvider.future);
    return api.listTenants();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final api = await ref.read(superAdminApiProvider.future);
      return api.listTenants();
    });
  }

  Future<void> remove(String id) async {
    final api = await ref.read(superAdminApiProvider.future);
    await api.deleteTenant(id);
    await refresh();
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> body) async {
    final api = await ref.read(superAdminApiProvider.future);
    final raw = await api.createTenantRaw(body);
    await refresh();
    return raw;
  }

  Future<Map<String, dynamic>> impersonate(String id) async {
    final api = await ref.read(superAdminApiProvider.future);
    return api.impersonateTenant(id);
  }
}

final tenantsProvider =
    AsyncNotifierProvider<TenantsController, List<Tenant>>(TenantsController.new);

final superAdminDashboardProvider =
    FutureProvider<Map<String, dynamic>>((ref) async {
  final api = await ref.read(superAdminApiProvider.future);
  return api.getDashboard();
});

final mrrSeriesProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final api = await ref.read(superAdminApiProvider.future);
  return api.getMrrSeries();
});

final forfaitDistributionProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final api = await ref.read(superAdminApiProvider.future);
  return api.getPlanDistribution();
});

final platformForfaitsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final api = await ref.read(superAdminApiProvider.future);
  return api.listPlans();
});

final platformOptionsListProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final api = await ref.read(superAdminApiProvider.future);
  return api.listPlatformOptions();
});

final platformSettingsProvider =
    FutureProvider<Map<String, dynamic>>((ref) async {
  final api = await ref.read(superAdminApiProvider.future);
  return api.getSettings();
});
