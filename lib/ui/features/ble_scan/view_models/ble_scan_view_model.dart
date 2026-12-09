import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../ble/ble_manager.dart';
import '../../../../domain/models/ble_models.dart';

/// 把蓝牙适配器、扫描状态和设备结果整理成扫描页需要的数据。
class BleScanViewModel extends ChangeNotifier {
  BleScanViewModel(this._bleManager);

  final BleManager _bleManager;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  bool _disposed = false;
  bool _changingScan = false;
  bool _deviceOpen = false;
  bool? _isSupported;
  BleAdapterState _adapterState = BleAdapterState.unknown;
  bool _isScanning = false;
  List<BleDevice> _devices = const [];
  String? _error;

  /// `null` 表示尚未完成 BLE 支持检查。
  bool? get isSupported => _isSupported;
  BleAdapterState get adapterState => _adapterState;
  bool get isScanning => _isScanning;

  /// 扫描进行中仍可选择设备。启动、停止或切换设备期间才锁定操作。
  bool get isBusy => _changingScan || _deviceOpen;

  // 适配器状态可能尚未读到。首次启动扫描时，插件可以按需请求权限。
  bool get canStartScan =>
      _isSupported == true &&
      !isBusy &&
      !_isScanning &&
      (_adapterState == BleAdapterState.on ||
          _adapterState == BleAdapterState.unknown);
  List<BleDevice> get devices => _devices;
  String? get error => _error;

  /// 检查 BLE 支持情况，并订阅后续的适配器状态和扫描结果。
  Future<void> initialize() async {
    try {
      final supported = await _bleManager.isSupported;
      if (_disposed) return;
      _isSupported = supported;
      if (!supported) return;

      _subscriptions.addAll([
        _bleManager.adapterState.listen((state) {
          _adapterState = state;
          _publish();
        }, onError: (Object error) => _report('读取蓝牙状态失败', error)),
        _bleManager.isScanning.listen((scanning) {
          // 扫描超时由底层处理，结束时通过这个流更新页面。
          _isScanning = scanning;
          _publish();
        }, onError: (Object error) => _report('读取扫描状态失败', error)),
        _bleManager.scanResults.listen((results) {
          // RSSI 越大表示接收到的信号越强，列表将信号较强的设备排在前面。
          final sorted = [...results]..sort((a, b) => b.rssi.compareTo(a.rssi));
          _devices = List.unmodifiable(sorted);
          _publish();
        }, onError: (Object error) => _report('扫描失败', error)),
      ]);
    } on Exception catch (error) {
      _isSupported = false;
      _report('初始化蓝牙失败', error);
    } finally {
      _publish();
    }
  }

  /// 清空上一轮结果，启动最多持续 10 秒的扫描。
  Future<void> startScan() async {
    if (!canStartScan) return;
    _changingScan = true;
    _error = null;
    _devices = const [];
    _publish();
    try {
      await _bleManager.startScan(timeout: const Duration(seconds: 10));
    } on Exception catch (error) {
      _report('扫描失败', error);
    } finally {
      _changingScan = false;
      _publish();
      // 页面可能在系统授权或启动扫描期间销毁，等请求返回后补做停止操作。
      if (_disposed) await _stopScan();
    }
  }

  Future<void> stopScan() async {
    if (isBusy || !_isScanning) return;
    _changingScan = true;
    _error = null;
    _publish();
    await _stopScan();
    _changingScan = false;
    _publish();
  }

  /// 停止扫描并暂停新的扫描或设备选择，直到设备页完成退出清理。
  Future<bool> prepareForDevice() async {
    if (isBusy) return false;
    _deviceOpen = true;
    _error = null;
    _publish();
    if (_isScanning && !await _stopScan()) {
      finishDevice(null);
      return false;
    }
    return true;
  }

  /// 恢复扫描页操作，并显示设备页退出时发生的断开错误。
  void finishDevice(String? cleanupError) {
    _deviceOpen = false;
    // 停止扫描失败也会走到这里，未收到断开错误时保留已有提示。
    if (cleanupError != null) _error = cleanupError;
    _publish();
  }

  Future<bool> _stopScan() async {
    try {
      await _bleManager.stopScan();
      _isScanning = false;
      return true;
    } on Exception catch (error) {
      _report('停止扫描失败', error);
      return false;
    }
  }

  void _report(String action, Object error) {
    _error = '$action：$error';
    _publish();
  }

  void _publish() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    // 启动或停止请求仍在执行时，由原请求处理收尾。
    if (_isScanning && !_changingScan) unawaited(_stopScan());
    super.dispose();
  }
}
