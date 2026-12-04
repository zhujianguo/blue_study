# BLE Study

用 Flutter 搭建的低功耗蓝牙（BLE）学习与调试工具，支持 Android 和 iOS。

## 已实现功能

- 开始和停止扫描，查看设备名称、标识和信号强度（RSSI）。
- 连接和断开单台设备，发现 GATT 服务和特征，查看 UUID 和支持的操作。
- 读取特征、写入十六进制字节、开启或关闭通知订阅，并查看最近收到的数据。

## 真机运行

项目通过 FVM 固定 Flutter 3.41.7。准备支持 BLE 的 Android 7.0 或 iOS 13 及以上真机，以及一台正在广播的 BLE 外设。

```bash
fvm install
fvm flutter pub get
fvm flutter devices
fvm flutter run -d <设备ID>
```

在真机上开启蓝牙，点击「开始扫描」并按提示授权。Android 12 及以上需要授予「附近的设备」权限。Android 11 及以下需要授予位置权限并开启系统定位。iOS 需要允许应用访问蓝牙。

选中支持连接的设备后，进入设备页查看服务和特征。对支持写入的特征，可以输入 `01 0A FF` 这样的十六进制字节。

项目默认按个人学习场景配置插件许可。插件条款要求商业使用取得商业许可，取得许可后使用 `--dart-define=BLE_COMMERCIAL_LICENSE=true` 启动或构建应用。[FlutterBluePlus 许可条款](https://pub.dev/packages/flutter_blue_plus/license)

## 项目结构

```text
lib/
├── main.dart                          # Flutter 入口
├── app/                              # 应用配置和依赖组装
├── domain/
│   └── models/                       # 设备、扫描状态和 GATT 模型
├── data/
│   └── ble/                          # 蓝牙管理接口和 FlutterBluePlus 实现
└── ui/features/
    ├── ble_scan/
    │   ├── view_models/              # 扫描状态和操作
    │   └── views/                    # 扫描页
    └── ble_device/
        ├── view_models/              # 连接状态和特征操作
        └── views/                    # 设备详情页
```

页面通过 ViewModel 调用 `BleManager` 扫描、连接设备及操作 GATT 特征。应用入口注入 `FlutterBluePlusManager`，由它封装插件调用、管理连接并转换数据。

## 本地检查

```bash
fvm flutter analyze
fvm flutter test
```
