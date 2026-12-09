import 'package:flutter/material.dart';

import '../../../../domain/models/ble_models.dart';
import '../view_models/ble_device_view_model.dart';

/// 展示单台设备的连接状态和 GATT 服务，通过 [BleDeviceViewModel] 发起操作。
class BleDevicePage extends StatelessWidget {
  const BleDevicePage({super.key, required this.viewModel});

  final BleDeviceViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final device = viewModel.device;
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final error = viewModel.error;
        final services = viewModel.services;
        return Scaffold(
          appBar: AppBar(
            leading: ModalRoute.canPopOf(context) == true
                ? IconButton(
                    tooltip: '返回',
                    icon: const BackButtonIcon(),
                    onPressed: () => Navigator.maybePop(context),
                  )
                : null,
            title: Text(
              device.name.isEmpty ? '未命名设备' : device.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // 错误信息固定在底部，滚动到列表中的任意特征时仍可看到。
          bottomNavigationBar: error == null
              ? null
              : Material(
                  color: theme.colorScheme.errorContainer,
                  child: SafeArea(
                    top: false,
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 720,
                          maxHeight: 120,
                        ),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              error,
                              style: TextStyle(
                                color: theme.colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      sliver: SliverToBoxAdapter(
                        child: _ConnectionControls(viewModel: viewModel),
                      ),
                    ),
                    if (viewModel.isBusy)
                      const SliverToBoxAdapter(
                        child: LinearProgressIndicator(semanticsLabel: '蓝牙操作中'),
                      ),
                    if (viewModel.isConnected)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                        sliver: SliverToBoxAdapter(
                          child: Text(
                            'GATT 服务（${services.length}）',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ),
                    if (viewModel.isConnected && services.isEmpty)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        sliver: SliverToBoxAdapter(
                          child: Text(
                            viewModel.isDiscovering ? '正在发现服务…' : '暂无服务',
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      sliver: SliverList.builder(
                        itemCount: services.length,
                        itemBuilder: (context, index) {
                          final service = services[index];
                          return _ServiceCard(
                            key: ValueKey(service.id),
                            service: service,
                            viewModel: viewModel,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ConnectionControls extends StatelessWidget {
  const _ConnectionControls({required this.viewModel});

  final BleDeviceViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = viewModel.connectionState;
    final status = switch (state) {
      BleConnectionState.disconnected => '未连接',
      BleConnectionState.connecting => '连接中…',
      BleConnectionState.connected => '已连接',
      BleConnectionState.disconnecting => '断开中…',
    };
    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(switch (state) {
                  BleConnectionState.connected => Icons.bluetooth_connected,
                  BleConnectionState.connecting => Icons.bluetooth_searching,
                  _ => Icons.bluetooth,
                }, color: theme.colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(status, style: theme.textTheme.titleMedium),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SelectableText(
              viewModel.device.id,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (viewModel.isConnected) ...[
                  OutlinedButton.icon(
                    onPressed: viewModel.isBusy
                        ? null
                        : viewModel.discoverServices,
                    icon: const Icon(Icons.refresh),
                    label: const Text('重新发现服务'),
                  ),
                  TextButton.icon(
                    onPressed: viewModel.isBusy ? null : viewModel.disconnect,
                    icon: const Icon(Icons.link_off),
                    label: const Text('断开连接'),
                  ),
                ] else
                  FilledButton.icon(
                    onPressed:
                        state == BleConnectionState.disconnected &&
                            !viewModel.isBusy
                        ? viewModel.connect
                        : null,
                    icon: const Icon(Icons.link),
                    label: const Text('连接设备'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    super.key,
    required this.service,
    required this.viewModel,
  });

  final BleService service;
  final BleDeviceViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        // 服务滚出屏幕再滚回来时，恢复用户展开或收起的状态。
        key: PageStorageKey(service.id),
        initiallyExpanded: true,
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        title: Text(
          service.uuid,
          style: theme.textTheme.titleSmall?.copyWith(fontFamily: 'monospace'),
        ),
        subtitle: Text('${service.characteristics.length} 个特征'),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final characteristic in service.characteristics)
            _CharacteristicPanel(
              characteristic: characteristic,
              viewModel: viewModel,
            ),
        ],
      ),
    );
  }
}

/// 依据特征声明的能力显示操作，并在连接断开或有操作进行时禁用按钮。
class _CharacteristicPanel extends StatelessWidget {
  const _CharacteristicPanel({
    required this.characteristic,
    required this.viewModel,
  });

  final BleCharacteristic characteristic;
  final BleDeviceViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = viewModel.valueFor(characteristic);
    final canOperate = viewModel.isConnected && !viewModel.isBusy;
    final isNotifying = viewModel.isNotifying(characteristic);
    final canWrite =
        characteristic.canWrite || characteristic.canWriteWithoutResponse;
    final canSubscribe = characteristic.canNotify || characteristic.canIndicate;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(height: 1),
          const SizedBox(height: 12),
          SelectableText(
            // 内部滚动位置使用独立的键，避免读到服务卡片保存的展开状态。
            key: PageStorageKey(('uuid', characteristic.id)),
            characteristic.uuid,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFamily: 'monospace',
            ),
          ),
          if (characteristic.canRead || canWrite || canSubscribe) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (characteristic.canRead)
                  OutlinedButton(
                    onPressed: canOperate
                        ? () => viewModel.read(characteristic)
                        : null,
                    child: const Text('读取'),
                  ),
                if (canWrite)
                  OutlinedButton(
                    onPressed: canOperate
                        ? () => _writeValue(context, characteristic, viewModel)
                        : null,
                    child: const Text('写入 HEX'),
                  ),
                if (canSubscribe)
                  FilledButton.tonal(
                    onPressed: canOperate
                        ? () => viewModel.setNotifications(
                            characteristic,
                            !isNotifying,
                          )
                        : null,
                    child: Text(isNotifying ? '取消订阅' : '订阅'),
                  ),
              ],
            ),
          ],
          // null 表示尚未收到数据，空列表表示设备返回了长度为零的数据。
          if (value != null) ...[
            const SizedBox(height: 8),
            Text('最近值（HEX）', style: theme.textTheme.labelMedium),
            const SizedBox(height: 4),
            SelectableText(
              key: PageStorageKey(('value', characteristic.id)),
              value.isEmpty ? '空值' : _formatHex(value),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 收集 HEX 字节和写入方式，确认后交给 ViewModel 写入特征。
Future<void> _writeValue(
  BuildContext context,
  BleCharacteristic characteristic,
  BleDeviceViewModel viewModel,
) async {
  final formKey = GlobalKey<FormState>();
  final supportsBothModes =
      characteristic.canWrite && characteristic.canWriteWithoutResponse;
  // 优先使用有响应写入。若特征仅支持无响应写入，直接使用该方式。
  var withoutResponse = !characteristic.canWrite;
  var bytes = <int>[];
  final request = await showDialog<({List<int> bytes, bool withoutResponse})>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('写入十六进制数据'),
      scrollable: true,
      content: Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'HEX 字节',
                hintText: '01 A0 FF',
                border: OutlineInputBorder(),
              ),
              validator: (input) =>
                  _parseHex(input ?? '') == null ? '请输入完整的十六进制字节' : null,
              onSaved: (input) => bytes = _parseHex(input ?? '')!,
            ),
            const SizedBox(height: 12),
            if (supportsBothModes)
              DropdownButtonFormField<bool>(
                decoration: const InputDecoration(labelText: '写入方式'),
                initialValue: false,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: false, child: Text('有响应')),
                  DropdownMenuItem(value: true, child: Text('无响应')),
                ],
                onChanged: (value) => withoutResponse = value ?? false,
              )
            else
              Text(withoutResponse ? '无响应写入' : '有响应写入'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        // 对话框打开期间也可能收到断开事件，提交按钮随连接状态更新。
        ListenableBuilder(
          listenable: viewModel,
          builder: (context, _) => FilledButton(
            onPressed: viewModel.isConnected && !viewModel.isBusy
                ? () {
                    final form = formKey.currentState!;
                    if (form.validate()) {
                      form.save();
                      Navigator.pop(context, (
                        bytes: bytes,
                        withoutResponse: withoutResponse,
                      ));
                    }
                  }
                : null,
            child: const Text('写入'),
          ),
        ),
      ],
    ),
  );
  // 等待用户输入期间，设备可能断开或详情页可能已被移除。
  if (request == null || !context.mounted || !viewModel.isConnected) return;
  await viewModel.write(
    characteristic,
    request.bytes,
    withoutResponse: request.withoutResponse,
  );
  if (context.mounted && viewModel.isConnected && viewModel.error == null) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('写入完成')));
  }
}

/// 支持 `01 A0 FF` 与 `01A0FF`，每两个十六进制字符解析为一个字节。
/// 空输入、非法字符或不完整的字节都返回 `null`。
List<int>? _parseHex(String input) {
  final hex = input.replaceAll(RegExp(r'\s+'), '');
  if (hex.length.isOdd || !RegExp(r'^[0-9a-fA-F]+$').hasMatch(hex)) {
    return null;
  }
  return [
    for (var index = 0; index < hex.length; index += 2)
      int.parse(hex.substring(index, index + 2), radix: 16),
  ];
}

String _formatHex(List<int> bytes) => bytes
    .map((byte) => byte.toRadixString(16).padLeft(2, '0').toUpperCase())
    .join(' ');
