import '../../domain/models/ble_models.dart';

/// 页面调用的 BLE 接口，涵盖适配器状态、扫描、单设备连接和 GATT 操作。
abstract interface class BleManager {
  /// 本机是否支持 BLE。通过 [adapterState] 查看蓝牙开关和授权状态。
  Future<bool> get isSupported;
  Stream<BleAdapterState> get adapterState;
  Stream<bool> get isScanning;

  /// 每次发出本轮扫描截至当时的设备列表。
  Stream<List<BleDevice>> get scanResults;

  /// 启动扫描，到达 [timeout] 后自动停止。结果通过 [scanResults] 发出。
  Future<void> startScan({required Duration timeout});
  Future<void> stopScan();

  /// 首次监听时发出当前连接状态，之后发出状态变化。
  Stream<BleConnectionState> connectionState(String deviceId);

  /// 连接由 [deviceId] 指定的设备，并等待连接完成。
  Future<void> connect(String deviceId);

  /// 断开指定设备。若设备仍在连接中，则取消这次连接。
  Future<void> disconnect(String deviceId);

  /// 发现当前连接中的 GATT 服务。重新连接后需要重新发现。
  Future<List<BleService>> discoverServices(String deviceId);
  Future<List<int>> readCharacteristic(BleCharacteristic characteristic);

  /// 将 [value] 中的原始字节写入特征，按 [withoutResponse] 选择写入方式。
  Future<void> writeCharacteristic(
    BleCharacteristic characteristic,
    List<int> value, {
    required bool withoutResponse,
  });

  /// 发出读取成功的值，以及订阅后设备发送的通知或指示（Indicate）。
  Stream<List<int>> characteristicValues(BleCharacteristic characteristic);

  /// 开启或关闭特征的通知或指示。需要接收首条数据时先监听 [characteristicValues]。
  Future<void> setNotifications(BleCharacteristic characteristic, bool enabled);
}
