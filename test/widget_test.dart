import 'dart:async';

import 'package:ble_study/app/ble_study_app.dart';
import 'package:ble_study/ble/ble_manager.dart';
import 'package:ble_study/domain/models/ble_models.dart';
import 'package:ble_study/ui/features/ble_device/view_models/ble_device_view_model.dart';
import 'package:ble_study/ui/features/ble_device/views/ble_device_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Scans, uses GATT characteristics, and releases the connection', (
    tester,
  ) async {
    final bleManager = _FakeBleManager();
    addTearDown(bleManager.dispose);
    await tester.pumpWidget(BleStudyApp(bleManager: bleManager));
    await tester.pumpAndSettle();

    await tester.tap(find.text('开始扫描'));
    await tester.pump();
    await tester.pump();
    expect(find.text('停止扫描'), findsOneWidget);
    expect(find.text('-42 dBm'), findsOneWidget);

    await tester.tap(find.text('Test peripheral'));
    await tester.pumpAndSettle();
    expect(bleManager.scanning, isFalse);
    await tester.tap(find.text('连接设备'));
    await tester.pumpAndSettle();
    expect(find.text('已连接'), findsOneWidget);
    expect(find.text('180F'), findsOneWidget);

    await tester.ensureVisible(find.text('读取'));
    await tester.tap(find.text('读取'));
    await tester.pumpAndSettle();
    expect(find.text('01 AF'), findsOneWidget);

    await tester.ensureVisible(find.text('写入 HEX'));
    await tester.tap(find.text('写入 HEX'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '1');
    await tester.tap(find.text('写入'));
    await tester.pumpAndSettle();
    expect(find.text('请输入完整的十六进制字节'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'de AD');
    await tester.tap(find.text('写入'));
    await tester.pumpAndSettle();
    expect(bleManager.written, [0xDE, 0xAD]);

    await tester.ensureVisible(find.text('订阅'));
    await tester.tap(find.text('订阅'));
    await tester.pumpAndSettle();
    expect(find.text('取消订阅'), findsOneWidget);
    bleManager.values.add([0xBC]);
    await tester.pumpAndSettle();
    expect(find.text('BC'), findsOneWidget);

    // 返回后检查连接和通知监听是否释放，再验证扫描页可以继续操作。
    await tester.tap(find.byTooltip('返回'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(bleManager.connected, isFalse);
    expect(bleManager.values.hasListener, isFalse);

    await tester.tap(find.text('开始扫描'));
    await tester.pump();
    expect(bleManager.scanning, isTrue);
    await tester.tap(find.text('停止扫描'));
    await tester.pumpAndSettle();
    expect(bleManager.scanning, isFalse);
  });

  testWidgets('GATT text stays selectable while the device page updates', (
    tester,
  ) async {
    final bleManager = _FakeBleManager();
    final viewModel = BleDeviceViewModel(bleManager, _FakeBleManager.device);
    addTearDown(bleManager.dispose);
    addTearDown(viewModel.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: BleDevicePage(viewModel: viewModel),
      ),
    );
    await viewModel.connect();
    await tester.pumpAndSettle();
    await viewModel.setNotifications(_FakeBleManager.characteristic, true);
    await tester.pumpAndSettle();

    final uuid = find.text(_FakeBleManager.characteristic.uuid);
    await tester.longPress(uuid);
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);

    // 模拟选中文字期间收到通知，覆盖特征值刷新引起的重建。
    bleManager.values.add([0xAB]);
    await tester.pumpAndSettle();
    expect(find.text('AB'), findsOneWidget);

    await tester.tap(find.text('180F'));
    await tester.pumpAndSettle();
    expect(uuid, findsNothing);
    await tester.tap(find.text('180F'));
    await tester.pumpAndSettle();
    expect(uuid, findsOneWidget);

    await tester.longPress(find.text('AB'));
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
    await bleManager.disconnect(_FakeBleManager.device.id);
    await tester.pumpAndSettle();
    expect(uuid, findsNothing);
    expect(find.text('Copy'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

/// 用固定外设和可控的事件流验证界面流程。
class _FakeBleManager implements BleManager {
  static const device = BleDevice(
    id: 'test-device',
    name: 'Test peripheral',
    rssi: -42,
    connectable: true,
  );
  static const characteristic = BleCharacteristic(
    id: 'battery-level',
    uuid: '2A19',
    canRead: true,
    canWrite: true,
    canNotify: true,
  );

  final _scanStates = StreamController<bool>.broadcast();
  final _results = StreamController<List<BleDevice>>.broadcast();
  final _connections = StreamController<BleConnectionState>.broadcast();
  final values = StreamController<List<int>>.broadcast();
  bool scanning = false;
  bool connected = false;
  List<int>? written;

  @override
  Future<bool> get isSupported async => true;

  @override
  Stream<BleAdapterState> get adapterState => Stream.value(BleAdapterState.on);

  @override
  Stream<bool> get isScanning => _scanStates.stream;

  @override
  Stream<List<BleDevice>> get scanResults => _results.stream;

  @override
  Future<void> startScan({required Duration timeout}) async {
    scanning = true;
    _scanStates.add(true);
    _results.add([device]);
  }

  @override
  Future<void> stopScan() async {
    scanning = false;
    _scanStates.add(false);
  }

  @override
  Stream<BleConnectionState> connectionState(String deviceId) =>
      _connections.stream;

  @override
  Future<void> connect(String deviceId) async {
    connected = true;
    _connections.add(BleConnectionState.connected);
  }

  @override
  Future<void> disconnect(String deviceId) async {
    connected = false;
    _connections.add(BleConnectionState.disconnected);
  }

  @override
  Future<List<BleService>> discoverServices(String deviceId) async => [
    BleService(id: 'battery', uuid: '180F', characteristics: [characteristic]),
  ];

  @override
  Future<List<int>> readCharacteristic(
    BleCharacteristic characteristic,
  ) async => [0x01, 0xAF];

  @override
  Future<void> writeCharacteristic(
    BleCharacteristic characteristic,
    List<int> value, {
    required bool withoutResponse,
  }) async {
    written = value;
  }

  @override
  Stream<List<int>> characteristicValues(BleCharacteristic characteristic) =>
      values.stream;

  @override
  Future<void> setNotifications(
    BleCharacteristic characteristic,
    bool enabled,
  ) async {}

  Future<void> dispose() => Future.wait([
    _scanStates.close(),
    _results.close(),
    _connections.close(),
    values.close(),
  ]);
}
