import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'admin_api.dart';
import 'api_client.dart';
import 'auth_api.dart';
import 'beneficiary_api.dart';
import 'pointage_api.dart';
import 'report_api.dart';
import 'team_api.dart';

final apiClientProvider = FutureProvider<ApiClient>((ref) async {
  return ApiClient.create();
});

final authApiProvider = FutureProvider<AuthApi>((ref) async {
  final client = await ref.watch(apiClientProvider.future);
  return AuthApi(client);
});

final pointageApiProvider = FutureProvider<PointageApi>((ref) async {
  final client = await ref.watch(apiClientProvider.future);
  return PointageApi(client);
});

final beneficiaryApiProvider = FutureProvider<BeneficiaryApi>((ref) async {
  final client = await ref.watch(apiClientProvider.future);
  return BeneficiaryApi(client);
});

final adminApiProvider = FutureProvider<AdminApi>((ref) async {
  final client = await ref.watch(apiClientProvider.future);
  return AdminApi(client);
});

final reportApiProvider = FutureProvider<ReportApi>((ref) async {
  final client = await ref.watch(apiClientProvider.future);
  return ReportApi(client);
});

final teamApiProvider = FutureProvider<TeamApi>((ref) async {
  final client = await ref.watch(apiClientProvider.future);
  return TeamApi(client);
});
