import 'dart:io';
import 'package:flutter/foundation.dart';
import 'flight_log_3d_gl_viewer_base.dart';
import 'flight_log_3d_gl_viewer.dart';
import '../services/flight_log_replay_service.dart';
import '../models/flight_log_entry.dart';

/// 平台工厂：根据平台创建对应的Flutter GL查看器实现
class FlightLog3DGLViewerPlatform {
  /// 创建平台特定的Flutter GL查看器
  static FlightLog3DGLViewerBase create({
    required FlightLogReplayService replayService,
    FlightLogEntry? currentEntry,
  }) {
    if (kIsWeb) {
      // Web平台：使用WebView方案（不实现Flutter GL）
      // 返回占位实现，实际应该使用WebView
      return FlightLog3DGLViewer(
        replayService: replayService,
        currentEntry: currentEntry,
      );
    } else if (Platform.isAndroid) {
      // Android平台：使用Android特定实现
      return FlightLog3DGLViewer(
        replayService: replayService,
        currentEntry: currentEntry,
      );
    } else if (Platform.isIOS) {
      // iOS平台：使用iOS特定实现
      return FlightLog3DGLViewer(
        replayService: replayService,
        currentEntry: currentEntry,
      );
    } else if (Platform.isMacOS) {
      // macOS平台：使用macOS特定实现
      return FlightLog3DGLViewer(
        replayService: replayService,
        currentEntry: currentEntry,
      );
    } else if (Platform.isWindows) {
      // Windows平台：使用Windows特定实现
      return FlightLog3DGLViewer(
        replayService: replayService,
        currentEntry: currentEntry,
      );
    } else if (Platform.isLinux) {
      // Linux平台：使用Linux特定实现
      return FlightLog3DGLViewer(
        replayService: replayService,
        currentEntry: currentEntry,
      );
    } else {
      // 未知平台：使用默认实现
      return FlightLog3DGLViewer(
        replayService: replayService,
        currentEntry: currentEntry,
      );
    }
  }

  /// 检查平台是否支持Flutter GL
  static bool isPlatformSupported() {
    if (kIsWeb) {
      return false; // Web平台使用WebView方案
    } else if (Platform.isAndroid) {
      return true; // Android支持，但需要threeegl.aar
    } else if (Platform.isIOS) {
      return true; // iOS支持
    } else if (Platform.isMacOS) {
      return true; // macOS支持
    } else if (Platform.isWindows) {
      return true; // Windows支持
    } else if (Platform.isLinux) {
      return false; // Linux需要openworld_gl fork
    } else {
      return false; // 未知平台
    }
  }

  /// 获取平台名称
  static String getPlatformName() {
    if (kIsWeb) {
      return 'Web';
    } else if (Platform.isAndroid) {
      return 'Android';
    } else if (Platform.isIOS) {
      return 'iOS';
    } else if (Platform.isMacOS) {
      return 'macOS';
    } else if (Platform.isWindows) {
      return 'Windows';
    } else if (Platform.isLinux) {
      return 'Linux';
    } else {
      return 'Unknown';
    }
  }
}
