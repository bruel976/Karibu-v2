import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/audit_log.dart';
import 'tenant_provider.dart';

class AuditLogsState {
  final List<AuditLog> items;
  final int page;
  final int lastPage;
  final int total;
  final String? action;
  final String? targetType;
  final String? du;
  final String? au;

  const AuditLogsState({
    required this.items,
    required this.page,
    required this.lastPage,
    required this.total,
    this.action,
    this.targetType,
    this.du,
    this.au,
  });

  AuditLogsState copyWith({
    List<AuditLog>? items,
    int? page,
    int? lastPage,
    int? total,
    String? action,
    String? targetType,
    String? du,
    String? au,
  }) {
    return AuditLogsState(
      items: items ?? this.items,
      page: page ?? this.page,
      lastPage: lastPage ?? this.lastPage,
      total: total ?? this.total,
      action: action ?? this.action,
      targetType: targetType ?? this.targetType,
      du: du ?? this.du,
      au: au ?? this.au,
    );
  }
}

class AuditLogsController extends AsyncNotifier<AuditLogsState> {
  static const int _perPage = 25;

  @override
  Future<AuditLogsState> build() async {
    return _fetch(page: 1);
  }

  Future<AuditLogsState> _fetch({
    required int page,
    String? action,
    String? targetType,
    String? du,
    String? au,
  }) async {
    final api = await ref.read(superAdminApiProvider.future);
    final result = await api.listAuditLogs(
      page: page,
      perPage: _perPage,
      action: action,
      targetType: targetType,
      du: du,
      au: au,
    );
    return AuditLogsState(
      items: result.items,
      page: result.page,
      lastPage: result.lastPage,
      total: result.total,
      action: action,
      targetType: targetType,
      du: du,
      au: au,
    );
  }

  // Convention de filtre : `null` conserve la valeur courante, une chaîne vide
  // la retire (on ne peut pas passer null pour effacer, null signifiant
  // « inchangé »).
  Future<void> setFilters({
    String? action,
    String? targetType,
    String? du,
    String? au,
  }) async {
    final current = state.value;
    String? resolve(String? next, String? prev) =>
        next == null ? prev : (next.isEmpty ? null : next);
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => _fetch(
        page: 1,
        action: resolve(action, current?.action),
        targetType: resolve(targetType, current?.targetType),
        du: resolve(du, current?.du),
        au: resolve(au, current?.au),
      ),
    );
  }

  Future<void> goToPage(int page) async {
    final current = state.value;
    if (current == null) return;
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => _fetch(
        page: page,
        action: current.action,
        targetType: current.targetType,
        du: current.du,
        au: current.au,
      ),
    );
  }

  Future<void> refresh() async {
    final current = state.value;
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => _fetch(
        page: current?.page ?? 1,
        action: current?.action,
        targetType: current?.targetType,
        du: current?.du,
        au: current?.au,
      ),
    );
  }
}

final auditLogsProvider =
    AsyncNotifierProvider<AuditLogsController, AuditLogsState>(
      AuditLogsController.new,
    );
