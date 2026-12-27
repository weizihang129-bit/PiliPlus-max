import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';

/// 每次受限转写独立监听。停止后即使 Wi-Fi 恢复，也不能继续旧请求。
final class TranscriptionNetwork {
  TranscriptionNetwork(this._check, this._changes);

  factory TranscriptionNetwork.mobile() {
    final connectivity = Connectivity();
    return TranscriptionNetwork(
      connectivity.checkConnectivity,
      connectivity.onConnectivityChanged,
    );
  }

  final Future<List<ConnectivityResult>> Function() _check;
  final Stream<List<ConnectivityResult>> _changes;
  final token = CancelToken();
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _blocked = false;

  void _block() {
    _blocked = true;
    if (!token.isCancelled) token.cancel('Wi-Fi 不可用');
  }

  void _observe(List<ConnectivityResult> networks) {
    if (!networks.contains(ConnectivityResult.wifi) ||
        networks.contains(ConnectivityResult.mobile) ||
        networks.contains(ConnectivityResult.none)) {
      _block();
    }
  }

  void ensureActive() {
    if (_blocked) throw StateError('无法确认 Wi-Fi 连接');
  }

  Future<void> check() async {
    ensureActive();
    try {
      _subscription ??= _changes.listen(
        _observe,
        onError: (Object _) => _block(),
        onDone: _block,
      );
      _observe(await _check().timeout(const Duration(seconds: 5)));
    } catch (_) {
      _block();
    }
    ensureActive();
  }

  bool get blocked => _blocked;

  Future<void> close() async {
    await _subscription?.cancel();
  }
}
