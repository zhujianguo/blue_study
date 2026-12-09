/// 本机蓝牙适配器的状态，包含系统开关和应用授权状态。
enum BleAdapterState {
  unknown,
  unavailable,
  unauthorized,
  turningOn,
  on,
  turningOff,
  off,
}

/// 远程设备的连接状态，包含页面发起连接或断开时的过渡状态。
enum BleConnectionState { disconnected, connecting, connected, disconnecting }

/// 本次扫描接收到的设备信息。
final class BleDevice {
  const BleDevice({
    required this.id,
    required this.name,
    required this.rssi,
    required this.connectable,
  });

  /// 系统提供的设备标识，格式因平台而异，连接时使用原值。
  final String id;

  /// 广播或系统提供的设备名，设备未命名时可为空。
  final String name;

  /// 接收信号强度（dBm）。数值越大表示接收到的信号越强。
  final int rssi;

  /// 广播是否表明设备可发起连接。
  final bool connectable;
}

/// 当前连接中发现的 GATT 服务及其特征。
final class BleService {
  BleService({
    required this.id,
    required this.uuid,
    required Iterable<BleCharacteristic> characteristics,
  }) : characteristics = List.unmodifiable(characteristics);

  /// 当前服务发现结果中的实例标识，用于区分相同 UUID 的服务。
  final String id;

  /// 蓝牙协议中的服务类型标识。
  final String uuid;
  final List<BleCharacteristic> characteristics;
}

/// GATT 特征及设备声明的读写和订阅能力。
final class BleCharacteristic {
  const BleCharacteristic({
    required this.id,
    required this.uuid,
    this.canRead = false,
    this.canWrite = false,
    this.canWriteWithoutResponse = false,
    this.canNotify = false,
    this.canIndicate = false,
  });

  /// 当前连接会话中的特征实例标识，供后续读写和订阅使用。
  /// 重连后使用新发现的特征实例。
  final String id;

  /// 蓝牙协议中的特征类型标识。同一设备可有多个相同 UUID 的实例。
  final String uuid;
  final bool canRead;

  /// 是否支持有响应写入。
  final bool canWrite;
  final bool canWriteWithoutResponse;
  final bool canNotify;

  /// 指示（Indicate）需要接收方确认收到，通知（Notify）无需确认。
  final bool canIndicate;
}

/// 携带可直接展示给用户的 BLE 错误提示。
final class BleException implements Exception {
  const BleException(this.message);

  final String message;

  @override
  String toString() => message;
}
