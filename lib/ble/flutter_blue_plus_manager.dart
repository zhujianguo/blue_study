import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../domain/models/ble_models.dart';
import 'ble_manager.dart';

/// 将 FlutterBluePlus 的事件和数据转换为应用使用的 BLE 模型。
final class FlutterBluePlusManager implements BleManager {
  static const _scanServiceIds = ['1826', 'FFF0', 'FEE0'];

  static const _commercialLicense = bool.fromEnvironment(
    'BLE_COMMERCIAL_LICENSE',
  );

  _ConnectionAttempt? _connectionAttempt;
  _GattSession? _gattSession;
  int _nextSessionId = 0;

  @override
  Future<bool> get isSupported => FlutterBluePlus.isSupported;

  @override
  Stream<BleAdapterState> get adapterState => FlutterBluePlus.adapterState
      .map(
        (state) => switch (state) {
          BluetoothAdapterState.unknown => BleAdapterState.unknown,
          BluetoothAdapterState.unavailable => BleAdapterState.unavailable,
          BluetoothAdapterState.unauthorized => BleAdapterState.unauthorized,
          BluetoothAdapterState.turningOn => BleAdapterState.turningOn,
          BluetoothAdapterState.on => BleAdapterState.on,
          BluetoothAdapterState.turningOff => BleAdapterState.turningOff,
          BluetoothAdapterState.off => BleAdapterState.off,
        },
      )
      .distinct();

  @override
  Stream<bool> get isScanning => FlutterBluePlus.isScanning.distinct();

  // 空闲时用 onScanResults 避免新监听者收到上一轮已结束的扫描结果。
  @override
  @override
  Stream<List<BleDevice>> get scanResults => FlutterBluePlus.onScanResults.map((
    results,
  ) {
    print('========== 原始 BLE 扫描结果 ==========');
    print('扫描结果数量: ${results.length}');
    for (final result in results) {
      print('设备名称: ${result.device.platformName}');
      print('设备ID: ${result.device.remoteId}');
      print('RSSI: ${result.rssi}');
      print('广播数据: ${result.advertisementData}');
      print('广播名称: ${result.advertisementData.advName}');
      print('Service UUID: ${result.advertisementData.serviceUuids}');
      print('Manufacturer Data: ${result.advertisementData.manufacturerData}');
      // msd 的前两个字节是按小端顺序排列的厂商 ID。
      final manufacturerHex = result.advertisementData.msd
          .map(
            (bytes) => bytes
                .map(
                  (byte) =>
                      byte.toRadixString(16).padLeft(2, '0').toUpperCase(),
                )
                .join(' '),
          )
          .join(' | ');
      debugPrint(
        'Manufacturer Data (MSD HEX): ${manufacturerHex.isEmpty ? '无' : manufacturerHex}',
      );
      print('Service Data: ${result.advertisementData.serviceData}');
      print('是否可连接: ${result.advertisementData.connectable}');
      print('--------------------------------------');
    }

    return List.unmodifiable(results.map(_toBleDevice));
  });

  @override
  Future<void> startScan({required Duration timeout}) => _withPermissionErrors(
    () => FlutterBluePlus.startScan(
      timeout: timeout,
      // 按广播中的服务 UUID 过滤，无需先连接设备发现服务。
      withServices: _scanServiceIds.map(Guid.new).toList(),
      continuousUpdates: true,
      // 对重复广播按设备采样，以减轻持续更新 RSSI 的开销。
      continuousDivisor: 4,
    ),
  );

  @override
  Future<void> stopScan() => FlutterBluePlus.stopScan();

  @override
  Stream<BleConnectionState> connectionState(String deviceId) =>
      BluetoothDevice.fromId(deviceId).connectionState.map(
        (state) => switch (state) {
          BluetoothConnectionState.disconnected =>
            BleConnectionState.disconnected,
          BluetoothConnectionState.connected => BleConnectionState.connected,
        },
      );

  @override
  Future<void> connect(String deviceId) async {
    if (_connectionAttempt != null) {
      throw const BleException('正在连接设备，请稍后重试。');
    }

    final device = BluetoothDevice.fromId(deviceId);
    final attempt = _ConnectionAttempt(device);
    _connectionAttempt = attempt;
    const cancelled = BleException('连接已取消。');
    try {
      // 切换设备前先清理上次断开未完成的连接，保持单设备连接。
      for (final connected in FlutterBluePlus.connectedDevices) {
        if (connected != device) {
          await _disconnectDevice(connected);
          if (connected.isConnected) {
            throw const BleException('上一个设备仍处于连接状态，请重试。');
          }
        }
      }
      if (attempt.cancelled) throw cancelled;
      await _withPermissionErrors(
        () => device.connect(
          license: _commercialLicense ? License.commercial : License.nonprofit,
          timeout: const Duration(seconds: 15),
          // Android 在连接后请求 150 字节的 ATT MTU，实际值由链路协商。
          mtu: 150,
        ),
      );
      if (attempt.cancelled) {
        // 如果取消请求与连接成功同时发生，补一次断开以免设备保持连接。
        if (device.isConnected) await _disconnectDevice(device);
        throw cancelled;
      }
    } finally {
      _connectionAttempt = null;
    }
  }

  @override
  Future<void> disconnect(String deviceId) async {
    final device = BluetoothDevice.fromId(deviceId);
    final attempt = _connectionAttempt;
    if (attempt != null && attempt.device == device) {
      // 连接可能仍在等待旧设备断开，先标记取消以阻止后续连接请求。
      attempt.cancelled = true;
    }
    await _disconnectDevice(device);
  }

  Future<void> _disconnectDevice(BluetoothDevice device) async {
    final session = _gattSession;
    try {
      // 跳过 GATT 操作队列，以便断开时中止正在进行的连接。
      await device.disconnect(queue: false, timeout: 10);
    } finally {
      if (session != null &&
          session.device == device &&
          device.isDisconnected) {
        _clearGattSession(session);
      }
    }
  }

  @override
  Future<List<BleService>> discoverServices(String deviceId) async {
    final device = BluetoothDevice.fromId(deviceId);
    if (device.isDisconnected) {
      throw const BleException('设备已断开，请重新连接。');
    }
    final session = _getGattSession(device);
    final primaryServices = await device.discoverServices(
      // 由页面按需重新发现服务，跳过插件额外订阅 Service Changed 的操作。
      subscribeToServicesChanged: false,
    );
    // 服务发现期间设备可能断开。只接受当前连接会话的结果。
    if (!identical(session, _gattSession) || device.isDisconnected) {
      throw const BleException('设备已断开，请重新连接。');
    }

    final services = primaryServices.expand(
      (service) => [service, ...service.includedServices],
    );
    final nativeCharacteristics = <String, BluetoothCharacteristic>{};
    final models = List<BleService>.unmodifiable(
      services.indexed.map((entry) {
        final (index, service) = entry;
        return BleService(
          id: '${session.id}/$index/${service.uuid.str128}',
          uuid: service.uuid.str128,
          characteristics: service.characteristics.map((characteristic) {
            final model = _toBleCharacteristic(session.id, characteristic);
            nativeCharacteristics[model.id] = characteristic;
            return model;
          }),
        );
      }),
    );
    // 整批替换缓存，后续读写用模型标识定位对应的插件特征对象。
    session.characteristics = nativeCharacteristics;
    return models;
  }

  @override
  Future<List<int>> readCharacteristic(
    BleCharacteristic characteristic,
  ) async =>
      List.unmodifiable(await _nativeCharacteristic(characteristic).read());

  @override
  Future<void> writeCharacteristic(
    BleCharacteristic characteristic,
    List<int> value, {
    required bool withoutResponse,
  }) => _nativeCharacteristic(
    characteristic,
  ).write(value, withoutResponse: withoutResponse);

  @override
  Stream<List<int>> characteristicValues(BleCharacteristic characteristic) =>
      _nativeCharacteristic(
        characteristic,
      ).onValueReceived.map(List.unmodifiable);

  @override
  Future<void> setNotifications(
    BleCharacteristic characteristic,
    bool enabled,
  ) async {
    await _nativeCharacteristic(characteristic).setNotifyValue(enabled);
  }

  // 扫描结果转换
  BleDevice _toBleDevice(ScanResult result) {
    final advertisedName = result.advertisementData.advName.trim();
    return BleDevice(
      id: result.device.remoteId.str,
      name: advertisedName.isEmpty
          ? result.device.platformName.trim()
          : advertisedName,
      rssi: result.rssi,
      connectable: result.advertisementData.connectable,
    );
  }

  BleCharacteristic _toBleCharacteristic(
    int sessionId,
    BluetoothCharacteristic characteristic,
  ) {
    final uuid = characteristic.uuid.str128;
    final properties = characteristic.properties;
    final primaryUuid = characteristic.primaryServiceUuid?.str128 ?? '';
    final serviceUuid = characteristic.serviceUuid.str128;
    // 会话编号隔离重连前后的特征，实例编号区分同一服务下重复的特征 UUID。
    return BleCharacteristic(
      id: '$sessionId/$primaryUuid/$serviceUuid/$uuid/${characteristic.instanceId}',
      uuid: uuid,
      canRead: properties.read,
      canWrite: properties.write,
      canWriteWithoutResponse: properties.writeWithoutResponse,
      canNotify: properties.notify,
      canIndicate: properties.indicate,
    );
  }

  BluetoothCharacteristic _nativeCharacteristic(
    BleCharacteristic characteristic,
  ) =>
      _gattSession?.characteristics[characteristic.id] ??
      (throw const BleException('找不到该特征，请重新发现服务。'));

  _GattSession _getGattSession(BluetoothDevice device) {
    final currentSession = _gattSession;
    if (currentSession != null) {
      if (currentSession.device == device) return currentSession;
      _clearGattSession(currentSession);
    }

    final session = _GattSession(++_nextSessionId, device);
    _gattSession = session;
    // 设备主动断开或失联时也要清理 GATT 缓存。
    session.connection = device.connectionState.listen((state) {
      if (state == BluetoothConnectionState.disconnected) {
        _clearGattSession(session);
      }
    });
    return session;
  }

  void _clearGattSession(_GattSession session) {
    // 旧连接的异步断开事件可能晚到，只清理该事件对应的当前会话。
    if (identical(_gattSession, session)) {
      _gattSession = null;
      session.characteristics.clear();
      unawaited(session.connection.cancel());
    }
  }

  // 将常见的权限和定位错误转换成页面可展示的提示。
  Future<void> _withPermissionErrors(Future<void> Function() operation) async {
    try {
      await operation();
    } on PlatformException catch (error) {
      final message = error.message ?? '';
      if (message.contains('Location services are required')) {
        throw const BleException('请打开系统定位服务后再扫描。');
      }
      if (message.contains('android.permission.ACCESS_FINE_LOCATION')) {
        throw const BleException('请在系统设置中允许定位权限后再扫描。');
      }
      if (message.contains('android.permission.BLUETOOTH_')) {
        throw const BleException('请在系统设置中允许附近设备权限后重试。');
      }
      rethrow;
    }
  }
}

final class _ConnectionAttempt {
  _ConnectionAttempt(this.device);

  final BluetoothDevice device;
  bool cancelled = false;
}

final class _GattSession {
  _GattSession(this.id, this.device);

  final int id;
  final BluetoothDevice device;
  late final StreamSubscription<BluetoothConnectionState> connection;
  Map<String, BluetoothCharacteristic> characteristics = {};
}
