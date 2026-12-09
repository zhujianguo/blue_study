import 'package:flutter/material.dart';

import '../ble/ble_manager.dart';
import '../domain/models/ble_models.dart';
import '../ui/features/ble_device/view_models/ble_device_view_model.dart';
import '../ui/features/ble_device/views/ble_device_page.dart';
import '../ui/features/ble_scan/view_models/ble_scan_view_model.dart';
import '../ui/features/ble_scan/views/ble_scan_page.dart';

/// 配置应用主题，并向扫描页和设备详情页提供同一个 [BleManager]。
class BleStudyApp extends StatelessWidget {
  const BleStudyApp({super.key, required this.bleManager});

  final BleManager bleManager;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF166B65);
    return MaterialApp(
      title: 'BLE Study',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: seed)),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
      ),
      home: _DeviceBrowser(bleManager: bleManager),
    );
  }
}

class _DeviceBrowser extends StatefulWidget {
  const _DeviceBrowser({required this.bleManager});

  final BleManager bleManager;

  @override
  State<_DeviceBrowser> createState() => _DeviceBrowserState();
}

class _DeviceBrowserState extends State<_DeviceBrowser> {
  late final _scan = BleScanViewModel(widget.bleManager)..initialize();

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  Future<void> _openDevice(BleDevice device) async {
    // 先结束扫描，再进入设备页。扫描页会等断开流程完成后恢复操作。
    if (!await _scan.prepareForDevice() || !mounted) return;

    final viewModel = BleDeviceViewModel(widget.bleManager, device);
    final route = MaterialPageRoute<void>(
      builder: (_) => BleDevicePage(viewModel: viewModel),
    );
    // 路由弹出时立即开始断开，此时返回动画可能仍在播放。
    await Navigator.of(context).push(route);
    final cleanupError = await viewModel.close();
    _scan.finishDevice(cleanupError);
    // 等返回动画结束后再释放 ViewModel，因为退出中的页面仍可能监听它。
    await route.completed;
    viewModel.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BleScanPage(viewModel: _scan, onDeviceSelected: _openDevice);
  }
}
