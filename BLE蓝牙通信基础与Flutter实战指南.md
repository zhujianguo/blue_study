> 整理自 ChatGPT 分享内容：BLE 通信方式、GATT、五种数据交互、跑步机架构与 Flutter 示例。

# BLE 蓝牙通信基础与 Flutter 实战指南

## 一、BLE 蓝牙通信概述

BLE（Bluetooth Low Energy，低功耗蓝牙）是一种面向低功耗设备的无线通信技术，广泛应用于智能手表、手环、跑步机、体脂秤等智能硬件。

BLE 通信主要分为两个层面：
1. **通信方式层**：广播、扫描、连接。
2. **数据交互层**：Read、Write、Write Without Response、Notify、Indicate。

需要注意：BLE 负责数据传输，而具体数据的业务含义通常由设备厂商定义的应用层协议决定。

---

## 二、BLE 的三种基本通信方式

### 2.1 Advertising（广播）

设备主动向外发送广播数据，其他设备可以通过扫描发现它。

特点：
- 不需要建立蓝牙连接。
- 数据包长度有限。
- 主要用于设备发现和广播信息传递。
- 可以携带设备名称、Service UUID、Manufacturer Data 等信息。

应用场景：
- 跑步机广播设备名称。
- APP 搜索附近的健身设备。
- 设备广播产品型号或识别信息。

### 2.2 Scanning（扫描）

手机主动扫描周围的 BLE 设备，获取设备广播数据。

特点：
- 手机接收设备广播。
- 可以根据设备名称过滤。
- 可以根据 Service UUID 过滤。
- 可以根据 Manufacturer Data 过滤。
- 扫描到设备不代表已经建立连接。

应用场景：

APP 搜索附近的 UREVO 跑步机，根据产品型号、广播信息过滤设备。

### 2.3 Connection（连接）

手机与 BLE 外设建立连接，之后通过 GATT 协议进行数据交互。

特点：
- 建立连接后才能进行常规 GATT 数据交互。
- 可以读取设备信息。
- 可以向设备发送控制指令。
- 可以订阅设备实时数据。
- 支持双向数据通信。

应用场景：

APP 连接跑步机，控制启动、停止、速度和坡度，并实时接收运动数据。

---

## 三、GATT 通信架构

GATT（Generic Attribute Profile）是 BLE 连接后进行数据交互的核心规范。

### 3.1 GATT 核心概念

| 概念 | 说明 |
| --- | --- |
| Central | 中心设备，通常是手机 APP |
| Peripheral | 外设，通常是跑步机 |
| GATT Client | 发起 GATT 请求的一方 |
| GATT Server | 提供 GATT 数据服务的一方 |
| Service | 服务，一个功能模块 |
| Characteristic | 特征值，具体的数据交互通道 |
| Descriptor | 特征描述符，用于描述或配置特征 |
| UUID | 服务、特征或描述符的唯一标识 |

### 3.2 Service 与 Characteristic 的关系

一个 BLE 设备可以包含多个 Service，每个 Service 可以包含多个 Characteristic。

例如跑步机：

```text
BLE Device
├── Device Information Service
│   ├── Firmware Version
│   ├── Hardware Version
│   └── Manufacturer Name
├── Control Service
│   ├── Control Characteristic
│   └── Control Response Characteristic
└── Data Service
    ├── Speed Characteristic
    ├── Distance Characteristic
    ├── Calories Characteristic
    └── Heart Rate Characteristic
```

其中：
- Service：定义功能模块。
- Characteristic：承载实际交互的数据。
- UUID：用于识别具体的服务和特征。

---

## 四、GATT 的五种数据交互方式

这是 BLE 开发最重要的部分。

### 4.1 Read（读取）

APP 主动向设备请求读取数据，设备返回对应数据。

通信过程：

```text
APP                      BLE 设备
 │                          │
 │ ──── Read Request ─────► │
 │                          │
 │ ◄──── Read Response ──── │
 │                          │
```

特点：
- 由 APP 主动发起。
- 设备返回读取结果。
- 适合读取相对静态的数据。

应用场景：
- 读取固件版本。
- 读取设备型号。
- 读取当前设备参数。
- 读取设备配置。

### 4.2 Write（有响应写入）

APP 向设备写入数据，设备在 ATT 协议层返回写入响应。

通信过程：

```text
APP                      BLE 设备
 │                          │
 │ ──── Write Request ────► │
 │                          │
 │ ◄──── Write Response ─── │
 │                          │
```

特点：
- APP 发送数据。
- 设备返回 ATT 写入响应。
- 可以获知协议层写入是否成功。
- 不代表设备已经执行完业务指令。

应用场景：
- 启动跑步机。
- 暂停跑步机。
- 设置跑步机速度。
- 设置坡度。

### 4.3 Write Without Response（无响应写入）

APP 向设备发送数据，不等待设备返回 ATT 写入响应。

通信过程：

```text
APP                      BLE 设备
 │                          │
 │ ──── Write Command ────► │
 │                          │
 │      （不等待 ATT 响应）    │
 │                          │
```

特点：
- 不需要设备返回 ATT 写入响应。
- 传输效率相对较高。
- APP 无法通过 ATT 响应判断设备是否成功接收。
- 需要业务层 ACK 才能确认设备是否执行成功。

应用场景：
- 高频控制指令。
- 连续数据传输。
- 对吞吐量有要求的场景。

### 4.4 Notify（通知）

设备主动向 APP 推送数据，APP 不需要每次主动读取。

通信过程：

```text
APP                      BLE 设备
 │                          │
 │ ─── Enable Notify ─────► │
 │                          │
 │ ◄─────── Notify ──────── │
 │ ◄─────── Notify ──────── │
 │ ◄─────── Notify ──────── │
 │                          │
```

特点：
- 设备主动推送。
- 不需要 APP 主动请求每一条数据。
- ATT 层不需要 APP 返回确认。
- 适合高频实时数据传输。

应用场景：
- 实时速度。
- 实时距离。
- 实时卡路里。
- 实时心率。
- 运动状态。

### 4.5 Indicate（指示）

设备主动向 APP 推送数据，APP 必须在 ATT 协议层返回确认。

通信过程：

```text
APP                      BLE 设备
 │                          │
 │ ── Enable Indicate ────► │
 │                          │
 │ ◄───── Indication ────── │
 │                          │
 │ ──── Confirmation ─────► │
 │                          │
```

特点：
- 设备主动推送。
- APP 需要返回 ATT 确认。
- 相比 Notify，增加了确认机制。
- 适合需要协议层确认的数据。

应用场景：
- 重要设备状态。
- 故障通知。
- 需要确认接收的消息。

注意：Indicate 的确认只代表 ATT 协议层收到确认，不代表 APP 已经完成业务处理。

---

## 五、五种数据交互方式对比

| 类型 | 通信方向 | 是否主动发起 | ATT 层是否有响应 | 典型场景 |
| --- | --- | --- | --- | --- |
| Read | APP → 设备 | APP | 有 | 读取设备信息 |
| Write | APP → 设备 | APP | 有 | 控制设备 |
| Write Without Response | APP → 设备 | APP | 无 | 高频数据写入 |
| Notify | 设备 → APP | 设备 | 无 | 实时数据推送 |
| Indicate | 设备 → APP | 设备 | 有确认 | 重要状态通知 |

### Notify 与 Indicate 的区别

| 对比维度 | Notify | Indicate |
| --- | --- | --- |
| 数据方向 | 设备 → APP | 设备 → APP |
| ATT 确认 | 不需要 | 需要 |
| 通信效率 | 较高 | 相对较低 |
| 协议层确认 | 无 | 有 |
| 适用场景 | 高频实时数据 | 需要确认的消息 |

### Write 与 Write Without Response 的区别

| 对比维度 | Write | Write Without Response |
| --- | --- | --- |
| ATT 写入响应 | 有 | 无 |
| 是否等待响应 | 是 | 否 |
| 传输效率 | 相对较低 | 相对较高 |
| 协议层写入确认 | 有 | 无 |
| 适用场景 | 普通控制指令 | 高频数据传输 |

---

## 六、跑步机 BLE 通信设计建议

以 Flutter APP 控制 UREVO 跑步机为例，可以采用以下通信设计。

### 6.1 APP → 跑步机

| 业务功能 | 推荐方式 | 说明 |
| --- | --- | --- |
| 启动 | Write | 发送启动命令 |
| 暂停 | Write | 发送暂停命令 |
| 停止 | Write | 发送停止命令 |
| 设置速度 | Write | 设置目标速度 |
| 设置坡度 | Write | 设置目标坡度 |
| 高频控制数据 | Write Without Response | 适合设备协议支持的高频传输 |

### 6.2 跑步机 → APP

| 业务功能 | 推荐方式 | 说明 |
| --- | --- | --- |
| 实时速度 | Notify | 实时推送速度 |
| 实时距离 | Notify | 实时推送距离 |
| 实时卡路里 | Notify | 实时推送卡路里 |
| 实时心率 | Notify | 实时推送心率 |
| 设备状态 | Notify / Indicate | 根据可靠性需求选择 |
| 故障状态 | Indicate | 需要协议层确认时使用 |

注意：上述是设计建议，实际使用哪种方式必须以设备固件开放的 Characteristic 属性为准。

---

## 七、Flutter 中如何实现

以 `flutter_reactive_ble` 为例。

### 7.1 五种方式对应的 API

| BLE 操作 | Flutter Reactive BLE API |
| --- | --- |
| Read | `readCharacteristic` |
| Write | `writeCharacteristicWithResponse` |
| Write Without Response | `writeCharacteristicWithoutResponse` |
| Notify | `subscribeToCharacteristic` |
| Indicate | `subscribeToCharacteristic` |

### 7.2 Write 示例

```dart
final characteristic = QualifiedCharacteristic(
  serviceId: serviceUuid,
  characteristicId: characteristicUuid,
  deviceId: deviceId,
);

await ble.writeCharacteristicWithResponse(
  characteristic,
  value: [0x01, 0x02, 0x03],
);
```

### 7.3 Write Without Response 示例

```dart
await ble.writeCharacteristicWithoutResponse(
  characteristic,
  value: [0x01, 0x02, 0x03],
);
```

### 7.4 Read 示例

```dart
final value = await ble.readCharacteristic(
  characteristic,
);
```

### 7.5 Notify / Indicate 示例

```dart
final subscription = ble
    .subscribeToCharacteristic(characteristic)
    .listen((data) {
  print('收到设备数据: $data');
});
```

使用结束后需要取消订阅：

```dart
await subscription.cancel();
```

注意：
- Notify 和 Indicate 通常都通过订阅特征值实现。
- 具体是哪种方式由 Characteristic 属性决定。
- 通常需要先配置 CCCD（Client Characteristic Configuration Descriptor）启用通知或指示。

---

## 八、BLE 传输层与应用层协议的区别

这是 BLE 开发中非常容易混淆的地方。

### 8.1 BLE 传输层

负责解决数据如何传输的问题。

例如：
- Read
- Write
- Write Without Response
- Notify
- Indicate

### 8.2 应用层协议

负责解决数据代表什么意思的问题。

例如收到一串数据：

```
0x1A13CFD0010237010601160103
```

这不是 BLE 标准定义的通信类型，而是设备厂商自定义的应用层协议。

一套常见的自定义协议可能包含：

| 字段 | 作用 |
| --- | --- |
| 帧头 | 标识消息开始 |
| 命令字 | 表示启动、暂停、设置速度等 |
| 数据长度 | 表示数据长度 |
| 数据内容 | 具体业务参数 |
| 校验位 | 检查数据完整性 |

具体字段、长度、字节序和校验算法必须以设备协议文档为准。

### 8.3 两层关系

```text
业务层
├── 启动跑步机
├── 设置速度
└── 获取运动数据
        │
        ▼
应用层协议
├── 命令字
├── 参数
├── 数据长度
└── 校验位
        │
        ▼
BLE GATT
├── Write
├── Notify
└── Indicate
        │
        ▼
BLE 无线传输
        │
        ▼
跑步机设备
```

---

## 九、BLE 开发中需要重点关注的问题

### 9.1 MTU 与数据分包

BLE 单次可传输的数据长度受 ATT MTU、Characteristic 属性及具体操作限制。

如果业务数据超过单次可传输长度，需要考虑：
- 数据分包。
- 分包序号。
- 数据重组。
- 数据完整性校验。
- 超时处理。

### 9.2 消息 ACK 机制

Write Without Response 没有 ATT 写入响应，因此重要控制指令可以设计业务层 ACK。

例如：

```text
APP                       跑步机
 │                          │
 │ ───── 启动指令 ────────► │
 │                          │
 │ ◄─── 启动成功 ACK ────── │
 │                          │
```

业务 ACK 可以确认设备是否成功处理指令。

### 9.3 超时与重发机制

建议重点考虑：
- 指令发送超时。
- ACK 超时。
- 失败重试次数。
- 重复指令处理。
- 指令序列号。
- 连接断开后的指令处理。

尤其是启动、停止、速度调整等控制指令，需要避免重发导致重复执行或状态异常。

### 9.4 Notify 数据处理

Notify 高频推送时，需要考虑：
- 数据解析。
- 粘包与分包。
- 数据缓存。
- 消息顺序。
- 重复数据。
- 异常数据过滤。

注意：GATT Notification 通常以 ATT PDU 为单位传输，但一个业务消息可能跨多个 Notification，也可能一个 Notification 包含多个业务数据，因此是否需要分包重组取决于厂商协议。

### 9.5 连接稳定性

还需要处理：
- 蓝牙断开。
- 设备超出通信范围。
- 手机蓝牙关闭。
- APP 进入后台。
- 系统蓝牙权限变化。
- 设备重连。
- Notify 订阅恢复。

---

## 十、总结

理解 BLE 可以记住三个层次：

**第一层：设备发现**
- Advertising：设备广播。
- Scanning：手机扫描。
- Connection：建立连接。

**第二层：数据交互**
- Read：主动读取。
- Write：有响应写入。
- Write Without Response：无响应写入。
- Notify：设备主动通知。
- Indicate：设备主动通知并等待 ATT 确认。

**第三层：业务协议**
- 命令字。
- 数据长度。
- 数据内容。
- 校验位。
- ACK。
- 超时与重试。

对于跑步机等智能硬件，建议将 BLE 连接管理、GATT 通信管理、应用层协议解析、业务控制逻辑分层设计，避免将所有逻辑都堆积在蓝牙管理类中。

这样更容易扩展不同设备型号，也更方便定位通信异常。
