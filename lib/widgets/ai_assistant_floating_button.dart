import 'dart:async';

import 'package:flutter/material.dart';
import '../services/storage_service.dart';
import '../services/storage_write_queue.dart';
import '../screens/ai_assistant_screen.dart';
import '../models/screen_context.dart';
import 'ai_assistant_button_icon.dart';
import '../utils/app_text.dart';

/// AI 助手悬浮按钮组件
class AIAssistantFloatingButton extends StatefulWidget {
  /// 当前界面上下文（可选）
  final ScreenContext? screenContext;

  /// 点击回调（用于显示悬浮窗口）
  final VoidCallback? onTap;

  const AIAssistantFloatingButton({
    super.key,
    this.screenContext,
    this.onTap,
  });

  @override
  State<AIAssistantFloatingButton> createState() =>
      _AIAssistantFloatingButtonState();
}

class _AIAssistantFloatingButtonState extends State<AIAssistantFloatingButton> {
  final StorageService _storageService = StorageService();

  static const double _buttonSize = 56.0;
  static const String _keyAiX = 'ai_assistant_button_x';
  static const String _keyAiY = 'ai_assistant_button_y';

  final ValueNotifier<Offset> _positionNotifier =
      ValueNotifier<Offset>(Offset.zero);

  // 指针交互相关（用 Listener 自己判定“点击 vs 拖动”，避免手机端手势竞争导致点击失效）
  static const double _tapSlop = 6.0; // 小于该位移视为点击
  int? _activePointer;
  Offset? _pointerDownPosition;
  Offset? _pointerDownOffset;
  bool _didDrag = false;

  Timer? _saveDebounce;

  @override
  void initState() {
    super.initState();
    _loadButtonPosition();
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _positionNotifier.dispose();
    super.dispose();
  }

  /// 加载按钮位置
  Future<void> _loadButtonPosition() async {
    if (!_storageService.isInitialized) {
      await _storageService.init();
    }

    final savedX = _storageService.getDouble(_keyAiX, 0.0);
    final savedY = _storageService.getDouble(_keyAiY, 0.0);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final screenSize = MediaQuery.of(context).size;

      if (savedX > 0 || savedY > 0) {
        final isValidPosition = savedX >= 0 &&
            savedY >= 0 &&
            savedX + _buttonSize <= screenSize.width &&
            savedY + _buttonSize <= screenSize.height;

        if (isValidPosition) {
          _positionNotifier.value = Offset(savedX, savedY);
          return;
        }
      }

      // 默认靠右、避开底栏/地图角控件，避免被姿态球或导航条挡住。
      final isMobile = screenSize.width < 600;
      final double defaultX = screenSize.width - _buttonSize - 16;
      final double defaultY = isMobile
          ? (screenSize.height * 0.42 - _buttonSize / 2)
              .clamp(80.0, screenSize.height - _buttonSize - 96)
          : (screenSize.height * 0.5 - _buttonSize / 2);
      _positionNotifier.value = Offset(defaultX, defaultY);
    });
  }

  void _scheduleSavePosition() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 260), () {
      _saveDebounce = null;
      final pos = _positionNotifier.value;
      StorageWriteQueue.instance.enqueue(() async {
        await _storageService.setDoublesParallel({
          _keyAiX: pos.dx,
          _keyAiY: pos.dy,
        });
      });
    });
  }

  /// 打开 AI 助手界面（使用悬浮窗口）
  void _openAIAssistant() {
    if (widget.onTap != null) {
      widget.onTap!();
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => AIAssistantScreen(
            screenContext: widget.screenContext,
          ),
          fullscreenDialog: true,
        ),
      );
    }
  }

  Offset _clampPositionToScreen(Offset pos) {
    final screenSize = MediaQuery.of(context).size;
    final newX = pos.dx.clamp(0.0, screenSize.width - _buttonSize);
    final newY = pos.dy.clamp(0.0, screenSize.height - _buttonSize);
    return Offset(newX, newY);
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_activePointer != null) return;
    _activePointer = event.pointer;
    _pointerDownPosition = event.position;
    _pointerDownOffset = _positionNotifier.value;
    _didDrag = false;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    if (_pointerDownPosition == null || _pointerDownOffset == null) return;
    final delta = event.position - _pointerDownPosition!;
    if (!_didDrag && delta.distance > _tapSlop) {
      _didDrag = true;
    }
    if (_didDrag) {
      _positionNotifier.value =
          _clampPositionToScreen(_pointerDownOffset! + delta);
    }
  }

  void _finishPointer(int pointerId, {required bool cancelled}) {
    if (pointerId != _activePointer) return;
    _activePointer = null;
    _pointerDownPosition = null;
    _pointerDownOffset = null;

    if (cancelled) return;
    if (_didDrag) {
      _scheduleSavePosition();
    } else {
      _openAIAssistant();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _positionNotifier,
      builder: (context, _) {
        final pos = _positionNotifier.value;
        return Positioned(
          left: pos.dx,
          top: pos.dy,
          child: Semantics(
            button: true,
            label: AppText.tr('AI助手', 'AI assistant'),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: (e) => _finishPointer(e.pointer, cancelled: false),
              onPointerCancel: (e) =>
                  _finishPointer(e.pointer, cancelled: true),
              child: AiAssistantButtonIcon(size: _buttonSize),
            ),
          ),
        );
      },
    );
  }
}
