import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/beneficiary_repository.dart';
import '../repositories/employee_repository.dart';
import '../repositories/pointage_repository.dart';
import '../services/connectivity_service.dart';

/// Centralized sync engine that listens for connectivity changes
/// and flushes all pending offline operations when back online.
class SyncEngine {
  SyncEngine(this._ref);
  final Ref _ref;

  StreamSubscription<bool>? _connectivitySub;
  bool _syncing = false;

  /// Start listening for connectivity changes.
  void start() {
    _connectivitySub?.cancel();
    _connectivitySub = ConnectivityService.instance.onStatusChange.listen((online) {
      if (online) {
        syncAll();
      }
    });
    // Initial sync attempt if already online
    if (ConnectivityService.instance.isOnline) {
      syncAll();
    }
  }

  void dispose() {
    _connectivitySub?.cancel();
  }

  /// Sync all pending operations across all repositories.
  Future<void> syncAll() async {
    if (_syncing) return;
    _syncing = true;

    try {
      final pointageRepo = _ref.read(pointageRepositoryProvider);
      final employeeRepo = _ref.read(employeeRepositoryProvider);
      final beneficiaryRepo = _ref.read(beneficiaryRepositoryProvider);

      // Sync in order: pointages first (most critical), then employees, then beneficiaries
      await pointageRepo.syncPending();
      await employeeRepo.syncPending();
      await beneficiaryRepo.syncPending();

      // Notify listeners that sync completed
      _ref.read(_syncStateProvider.notifier).set(SyncState.synced);
    } catch (_) {
      _ref.read(_syncStateProvider.notifier).set(SyncState.error);
    } finally {
      _syncing = false;
    }
  }

  /// Get total pending operations count.
  Future<int> getTotalPendingCount() async {
    final pointageRepo = _ref.read(pointageRepositoryProvider);
    final employeeRepo = _ref.read(employeeRepositoryProvider);
    final beneficiaryRepo = _ref.read(beneficiaryRepositoryProvider);

    final counts = await Future.wait([
      pointageRepo.getPendingCount(),
      employeeRepo.getPendingCount(),
      beneficiaryRepo.getPendingCount(),
    ]);

    return counts.reduce((a, b) => a + b);
  }
}

enum SyncState { synced, syncing, pendingSync, error }

class _SyncStateNotifier extends Notifier<SyncState> {
  @override
  SyncState build() => SyncState.synced;

  void set(SyncState value) => state = value;
}

final _syncStateProvider = NotifierProvider<_SyncStateNotifier, SyncState>(
    _SyncStateNotifier.new);

/// Public provider for UI to watch sync state.
final syncStateProvider = Provider<SyncState>((ref) {
  final online = ref.watch(isOnlineProvider);
  final state = ref.watch(_syncStateProvider);
  if (!online) return SyncState.pendingSync;
  return state;
});

/// Provider for the total number of pending operations.
final pendingCountProvider = FutureProvider<int>((ref) async {
  // Re-evaluate when sync state changes
  ref.watch(syncStateProvider);
  final engine = ref.read(syncEngineProvider);
  return engine.getTotalPendingCount();
});

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final engine = SyncEngine(ref);
  ref.onDispose(() => engine.dispose());
  return engine;
});
