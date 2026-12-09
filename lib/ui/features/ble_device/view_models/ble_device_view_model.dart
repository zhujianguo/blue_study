import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../ble/ble_manager.dart';
import '../../../../domain/models/ble_models.dart';

/// 管理单台设备的页面状态，协调连接、服务发现和 GATT 特征操作。
class BleDeviceViewModel extends ChangeNotifier {
  BleDeviceViewModel(this._bleManager, this.device) {
    _connectionSubscription = _bleManager
        .connectionState(device.id)
        .listen(
          _onConnectionState,
          onError: (Object error) => _report('读取连接状态失败', error),
        );
  }

  final BleManager _bleManager;
  final BleDevice device;
  late final StreamSubscription<BleConnectionState> _connectionSubscription;
  final Map<String, StreamSubscription<List<int>>> _notifications = {};
  final Map<String, List<int>> _values = {};
  BleConnectionState _connectionState = BleConnectionState.disconnected;
  List<BleService> _services = const [];
  bool _isBusy = false;
  bool _isDiscovering = false;
  bool _closed = false;

  // 异步操作记录开始时的会话编号，断开后用它识别迟到的结果。
  int _session = 0;
  String? _error;

  /// 当前设备的连接状态，包括连接中、已连接、断开中和已断开。
  BleConnectionState get connectionState => _connectionState;

  /// 是否正在与设备建立 BLE 连接。
  bool get isConnecting => _connectionState == BleConnectionState.connecting;

  /// 是否已建立 BLE 连接。此时 GATT 服务可能仍在发现中或尚未发现。
  bool get isConnected => _connectionState == BleConnectionState.connected;

  /// 是否正在查询当前连接中的 GATT 服务及其特征。
  bool get isDiscovering => _isDiscovering;

  /// 是否有页面操作正在执行，例如连接、发现服务、读写或切换通知订阅。
  /// 为 `true` 时，其他连接或 GATT 操作会被忽略。
  bool get isBusy => _isBusy;

  /// 当前连接中最近一次成功发现的 GATT 服务列表，断开时清空。
  List<BleService> get services => _services;

  /// 当前可显示的错误提示。`null` 表示没有错误提示。
  String? get error => _error;

  /// 最近一次读取或收到的特征值。`null` 表示尚未收到数据。
  List<int>? valueFor(BleCharacteristic characteristic) =>
      _values[characteristic.id];

  bool isNotifying(BleCharacteristic characteristic) =>
      _notifications.containsKey(characteristic.id);

  /// 更新页面连接状态，并在连接成功后自动发现 GATT 服务。
  Future<void> connect() async {
    if (_connectionState != BleConnectionState.disconnected ||
        !device.connectable) {
      return;
    }

    await _run('连接失败', () async {
      final session = _session;
      _connectionState = BleConnectionState.connecting;
      _publish();
      try {
        await _bleManager.connect(device.id);
      } on Exception {
        // 连接过程中也可能收到设备状态事件，仅在仍处于连接中时恢复状态。
        if (isConnecting) _connectionState = BleConnectionState.disconnected;
        rethrow;
      }
      if (_closed || session != _session) return;

      _connectionState = BleConnectionState.connected;
      await _loadServices();
    });
  }

  Future<void> disconnect() async {
    if (!isConnected) return;
    await _run('断开连接失败', () async {
      _connectionState = BleConnectionState.disconnecting;
      _publish();
      try {
        await _bleManager.disconnect(device.id);
      } on Exception {
        if (_connectionState == BleConnectionState.disconnecting) {
          _connectionState = BleConnectionState.connected;
        }
        rethrow;
      }
      _onConnectionState(BleConnectionState.disconnected);
    });
  }

  /// 查询当前连接中的 GATT 服务及其特征，允许连接成功后手动重试。
  /// 查询失败时保留连接和已有的服务列表。
  Future<void> discoverServices() async {
    if (!isConnected) return;
    await _run('发现服务失败', _loadServices);
  }

  Future<void> read(BleCharacteristic characteristic) async {
    if (!isConnected || !characteristic.canRead) return;
    await _run('读取特征失败', () async {
      final session = _session;
      final value = await _bleManager.readCharacteristic(characteristic);
      if (_isCurrent(session)) {
        _values[characteristic.id] = List.unmodifiable(value);
      }
    });
  }

  Future<void> write(
    BleCharacteristic characteristic,
    List<int> bytes, {
    required bool withoutResponse,
  }) async {
    final writable = withoutResponse
        ? characteristic.canWriteWithoutResponse
        : characteristic.canWrite;
    if (!isConnected || !writable) return;
    await _run('写入特征失败', () async {
      if (bytes.isEmpty || bytes.any((byte) => byte < 0 || byte > 255)) {
        throw const FormatException('请输入有效的十六进制字节');
      }
      await _bleManager.writeCharacteristic(
        characteristic,
        bytes,
        withoutResponse: withoutResponse,
      );
    });
  }

  Future<void> setNotifications(
    BleCharacteristic characteristic,
    bool enabled,
  ) async {
    if (!isConnected ||
        !(characteristic.canNotify || characteristic.canIndicate) ||
        isNotifying(characteristic) == enabled) {
      return;
    }
    await _run(enabled ? '开启通知失败' : '关闭通知失败', () async {
      final id = characteristic.id;
      final session = _session;
      if (enabled) {
        // 先监听再开启外设通知，以便接收订阅成功后立即发来的数据。
        _notifications[id] = _bleManager
            .characteristicValues(characteristic)
            .listen(
              (value) {
                if (!_isCurrent(session)) return;
                _values[id] = List.unmodifiable(value);
                _publish();
              },
              onError: (Object error) {
                if (_isCurrent(session)) _report('接收特征值失败', error);
              },
            );
      }
      try {
        await _bleManager.setNotifications(characteristic, enabled);
      } on Exception {
        if (enabled) await _notifications.remove(id)?.cancel();
        rethrow;
      }
      if (!enabled) await _notifications.remove(id)?.cancel();
    });
  }

  Future<void> _loadServices() async {
    final session = _session;
    _isDiscovering = true;
    _publish();
    try {
      final services = await _bleManager.discoverServices(device.id);
      // 设备断开或页面退出后，迟到的结果不应重新填充服务列表。
      if (!_isCurrent(session)) return;

      _services = List.unmodifiable(services);
      // 重新发现服务时，清理已消失的特征对应的订阅和最近值。
      final ids = services
          .expand((service) => service.characteristics)
          .map((characteristic) => characteristic.id)
          .toSet();
      final removed = _notifications.keys
          .where((id) => !ids.contains(id))
          .toList();
      for (final id in removed) {
        unawaited(_notifications.remove(id)!.cancel());
      }
      _values.removeWhere((id, _) => !ids.contains(id));
    } on Exception catch (error) {
      if (_isCurrent(session)) _report('发现服务失败', error);
    } finally {
      _isDiscovering = false;
      _publish();
    }
  }

  void _onConnectionState(BleConnectionState state) {
    if (_closed || state == _connectionState) return;
    switch (state) {
      case BleConnectionState.connected:
        if (_connectionState == BleConnectionState.disconnecting) return;
        _connectionState = state;
        _publish();
        if (!isBusy) unawaited(discoverServices());
      case BleConnectionState.disconnected:
        // 连接状态流会先回放当前状态。连接中的失败由 connect() 统一处理。
        if (isConnecting) return;
        final unexpected = isConnected;
        _connectionState = state;
        _clearSession();
        if (unexpected) _error = '设备连接已断开';
        _publish();
      case BleConnectionState.connecting:
      case BleConnectionState.disconnecting:
        break;
    }
  }

  bool _isCurrent(int session) =>
      !_closed && isConnected && session == _session;

  void _clearSession() {
    // 先使进行中的异步操作失效，再释放当前连接的数据和监听。
    _session++;
    _services = const [];
    _values.clear();
    for (final subscription in _notifications.values) {
      unawaited(subscription.cancel());
    }
    _notifications.clear();
  }

  // 每次只执行一个页面操作，并统一发布忙碌状态和错误。
  Future<void> _run(String failure, Future<void> Function() operation) async {
    if (_closed || _isBusy) return;
    _isBusy = true;
    _error = null;
    _publish();
    try {
      await operation();
    } on Exception catch (error) {
      _report(failure, error);
    } finally {
      _isBusy = false;
      _publish();
    }
  }

  void _report(String action, Object error) {
    _error = '$action：$error';
    _publish();
  }

  void _publish() {
    if (!_closed) notifyListeners();
  }

  /// 退出设备页时停止监听，并尝试取消正在连接或断开已连接的设备。
  /// 返回的错误文本可以显示在扫描页。
  Future<String?> close() async {
    if (_closed) return null;
    // 清理开始后停止刷新页面，忽略断开期间到达的回调。
    _closed = true;
    final shouldDisconnect =
        _connectionState != BleConnectionState.disconnected;
    _clearSession();
    unawaited(_connectionSubscription.cancel());
    if (!shouldDisconnect) return null;
    try {
      await _bleManager.disconnect(device.id);
      return null;
    } on Exception catch (error) {
      return '退出设备时断开连接失败：$error';
    }
  }

  @override
  void dispose() {
    unawaited(close());
    super.dispose();
  }
}
