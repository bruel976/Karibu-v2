import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reactive connectivity service that exposes a stream of online/offline status.
class ConnectivityService {
  ConnectivityService._();
  static final instance = ConnectivityService._();

  final _controller = StreamController<bool>.broadcast();
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _isOnline = true;

  bool get isOnline => _isOnline;
  Stream<bool> get onStatusChange => _controller.stream;

  Future<void> init() async {
    final results = await Connectivity().checkConnectivity();
    _isOnline = results.any((r) => r != ConnectivityResult.none);
    _sub = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online != _isOnline) {
        _isOnline = online;
        _controller.add(online);
      }
    });
  }

  void dispose() {
    _sub?.cancel();
    _controller.close();
  }
}

/// Riverpod provider that rebuilds whenever connectivity changes.
final connectivityProvider = StreamProvider<bool>((ref) async* {
  yield ConnectivityService.instance.isOnline;
  yield* ConnectivityService.instance.onStatusChange;
});

/// Simple sync provider for immediate checks.
final isOnlineProvider = Provider<bool>((ref) {
  return ref.watch(connectivityProvider).whenOrNull(data: (v) => v) ?? true;
});
