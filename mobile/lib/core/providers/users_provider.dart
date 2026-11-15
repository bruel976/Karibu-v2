import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/team_user.dart';
import 'tenant_provider.dart';

class UsersController extends AsyncNotifier<List<TeamUser>> {
  @override
  Future<List<TeamUser>> build() async {
    final api = await ref.read(superAdminApiProvider.future);
    return api.listAllUsers();
  }

  Future<void> refresh() async {
    final api = await ref.read(superAdminApiProvider.future);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => api.listAllUsers());
  }
}

final usersProvider = AsyncNotifierProvider<UsersController, List<TeamUser>>(
  UsersController.new,
);
