import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_providers.dart';

/// Live tenant settings from `GET /tenant/settings`.
final tenantSettingsProvider =
    AsyncNotifierProvider<TenantSettingsController, Map<String, dynamic>>(
  TenantSettingsController.new,
);

class TenantSettingsController
    extends AsyncNotifier<Map<String, dynamic>> {
  @override
  Future<Map<String, dynamic>> build() async {
    final api = await ref.watch(adminApiProvider.future);
    return api.getTenantSettings();
  }

  Future<void> patch(Map<String, dynamic> changes) async {
    final api = await ref.read(adminApiProvider.future);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => api.updateTenantSettings(changes));
  }
}
