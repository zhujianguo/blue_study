import 'package:flutter/material.dart';

import 'app/ble_study_app.dart';
import 'data/ble/flutter_blue_plus_manager.dart';

void main() {
  // 应用入口创建蓝牙插件实现，页面通过 BleManager 接口使用它。
  runApp(BleStudyApp(bleManager: FlutterBluePlusManager()));
}
