import 'package:flutter/material.dart';

import '../../../../domain/models/ble_models.dart';
import '../view_models/ble_scan_view_model.dart';

/// 附近设备列表，随 [BleScanViewModel] 的扫描状态和结果刷新。
class BleScanPage extends StatelessWidget {
  const BleScanPage({
    super.key,
    required this.viewModel,
    required this.onDeviceSelected,
  });

  /// 由应用入口持有，进入设备详情后仍保留扫描列表。
  final BleScanViewModel viewModel;

  /// 由应用入口处理设备选择以及后续页面导航。
  final ValueChanged<BleDevice> onDeviceSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('BLE Study')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListenableBuilder(
              listenable: viewModel,
              builder: (context, _) {
                final devices = viewModel.devices;
                final error = viewModel.error;
                final scanning = viewModel.isScanning;
                return CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      sliver: SliverToBoxAdapter(
                        child: _ScanControls(viewModel: viewModel),
                      ),
                    ),
                    // 停止扫描和断开设备都需要等待，期间仍显示进度提示。
                    if (viewModel.isBusy || scanning)
                      const SliverToBoxAdapter(
                        child: LinearProgressIndicator(semanticsLabel: '扫描状态'),
                      ),
                    if (error != null)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                        sliver: SliverToBoxAdapter(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              error,
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ),
                        ),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                      sliver: SliverToBoxAdapter(
                        child: Text(
                          '附近设备（${devices.length}）',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ),
                    if (devices.isEmpty)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        sliver: SliverToBoxAdapter(
                          child: Text(
                            scanning ? '正在查找设备…' : '暂无设备',
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      sliver: SliverList.builder(
                        itemCount: devices.length,
                        itemBuilder: (context, index) {
                          final device = devices[index];
                          return _DeviceTile(
                            key: ValueKey(device.id),
                            device: device,
                            // 不可连接的广播仍会展示，正在处理扫描或切换页面时暂停选择。
                            onTap: device.connectable && !viewModel.isBusy
                                ? () => onDeviceSelected(device)
                                : null,
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ScanControls extends StatelessWidget {
  const _ScanControls({required this.viewModel});

  final BleScanViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scanning = viewModel.isScanning;
    final state = viewModel.adapterState;
    final status = viewModel.isSupported == false
        ? '此设备不支持低功耗蓝牙'
        : switch (state) {
            BleAdapterState.unknown => '正在检查蓝牙状态',
            BleAdapterState.unavailable => '蓝牙不可用',
            BleAdapterState.unauthorized => '请在系统设置中允许使用蓝牙',
            BleAdapterState.turningOn => '蓝牙正在开启',
            BleAdapterState.on => '蓝牙已开启',
            BleAdapterState.turningOff => '蓝牙正在关闭',
            BleAdapterState.off => '请开启系统蓝牙',
          };
    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          spacing: 16,
          runSpacing: 12,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(switch (state) {
                  BleAdapterState.on => Icons.bluetooth,
                  BleAdapterState.off => Icons.bluetooth_disabled,
                  _ => Icons.bluetooth_searching,
                }, color: theme.colorScheme.primary),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(status, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            if (scanning)
              FilledButton.tonalIcon(
                onPressed: viewModel.isBusy ? null : viewModel.stopScan,
                icon: const Icon(Icons.stop_rounded),
                label: const Text('停止扫描'),
              )
            else
              FilledButton.icon(
                onPressed: viewModel.canStartScan && !viewModel.isBusy
                    ? viewModel.startScan
                    : null,
                icon: const Icon(Icons.radar),
                label: const Text('开始扫描'),
              ),
          ],
        ),
      ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({super.key, required this.device, required this.onTap});

  final BleDevice device;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Icon(
          device.connectable ? Icons.bluetooth : Icons.bluetooth_searching,
          color: theme.colorScheme.primary,
        ),
        title: Text(device.name.isEmpty ? '未命名设备' : device.name),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(device.id, style: const TextStyle(fontFamily: 'monospace')),
            const SizedBox(height: 4),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text('${device.rssi} dBm'),
                Text(device.connectable ? '可连接' : '不可连接'),
              ],
            ),
          ],
        ),
        trailing: device.connectable ? const Icon(Icons.chevron_right) : null,
        onTap: onTap,
      ),
    );
  }
}
