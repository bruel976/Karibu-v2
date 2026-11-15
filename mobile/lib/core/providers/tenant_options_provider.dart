import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/admin_api.dart';
import '../api/api_providers.dart';

/// Provides the tenant's effective options from the API.
final tenantOptionsProvider =
    AsyncNotifierProvider<TenantOptionsController, List<TenantOption>>(
  TenantOptionsController.new,
);

class TenantOptionsController extends AsyncNotifier<List<TenantOption>> {
  @override
  Future<List<TenantOption>> build() async {
    final api = await ref.watch(adminApiProvider.future);
    return api.getTenantOptions();
  }

  Future<void> toggle(String slug, bool enabled) async {
    final api = await ref.read(adminApiProvider.future);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => api.toggleTenantOption(slug, enabled));
  }
}

/// Convenience: check if a specific option is enabled for the current tenant.
/// Returns `true` while loading (permissive) or if the option is enabled.
bool hasOption(List<TenantOption>? options, String slug) {
  if (options == null) return true; // permissive while loading
  return options.any((o) => o.slug == slug && o.enabled);
}
