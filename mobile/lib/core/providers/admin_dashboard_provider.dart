import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_providers.dart';

/// Live dashboard payload from `GET /tenant/dashboard`. Returns the raw
/// `data` map so screens can pick the fields they care about without
/// going through a typed model.
final adminDashboardProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final api = await ref.watch(adminApiProvider.future);
  return api.getDashboard();
});
