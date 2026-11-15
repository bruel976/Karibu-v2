import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_providers.dart';
import '../models/team_member.dart';

class TeamController extends AsyncNotifier<List<TeamMember>> {
  @override
  Future<List<TeamMember>> build() async {
    final api = await ref.read(teamApiProvider.future);
    return _management(await api.listMembers());
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final api = await ref.read(teamApiProvider.future);
      return _management(await api.listMembers());
    });
  }

  Future<void> add({
    required String nom,
    required String prenom,
    required String telephone,
    required String email,
  }) async {
    final api = await ref.read(teamApiProvider.future);
    await api.createMember(
      nom: nom,
      prenom: prenom,
      telephone: telephone,
      email: email,
    );
    await refresh();
  }

  Future<void> updateMember(String id, Map<String, dynamic> patch) async {
    final api = await ref.read(teamApiProvider.future);
    await api.updateMember(id, patch);
    await refresh();
  }

  Future<void> remove(String id) async {
    final api = await ref.read(teamApiProvider.future);
    await api.deleteMember(id);
    await refresh();
  }
}

/// `/tenant/team` liste tous les comptes du tenant, employés de terrain
/// compris : cette section ne garde que la gestion (rôles non `employee`).
List<TeamMember> _management(List<TeamMember> members) =>
    members.where((m) => m.role != 'employee').toList();

final teamProvider = AsyncNotifierProvider<TeamController, List<TeamMember>>(
  TeamController.new,
);
