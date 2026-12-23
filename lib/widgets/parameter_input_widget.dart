import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../services/parameter_xml_parser.dart';
import '../services/parameter_translation_service.dart';
import '../services/ap_enum_catalog_service.dart';
import '../config/app_theme.dart';
import '../l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';

/// 按可用宽度计算位掩码网格列数：屏越宽列越多，窄屏自动降到 1–2 列。
/// 单独抽成纯函数，方便回归测试直接验证不同屏宽下的排布。
int bitmaskGridColumns(
  double availableWidth, {
  double minChipWidth = 150,
  double spacing = 8,
}) {
  if (availableWidth <= 0) return 1;
  return math.max(
    1,
    (availableWidth + spacing) ~/ (minChipWidth + spacing),
  );
}

/// 等宽方块宽度，保证同一行的 chip 严丝合缝填满可用宽度。
double bitmaskChipWidth(
  double availableWidth, {
  double minChipWidth = 150,
  double spacing = 8,
}) {
  final columns = bitmaskGridColumns(
    availableWidth,
    minChipWidth: minChipWidth,
    spacing: spacing,
  );
  return math.max(
    80.0,
    (availableWidth - spacing * (columns - 1)) / columns,
  );
}

/// 行内 chip 预览需要的最小宽度。
///
/// 参数表在「横屏但窗口不宽」时会把值列压到 200px 上下，此时再铺
/// chip 预览会出现：`参数值: 0 (0b0)` 被挤成竖排单字、方块一行一个，
/// 整个参数行被撑成十几行高。低于这个宽度只留一行触发器，选项放进弹窗。
const double bitmaskInlinePreviewMinWidth = 320;

/// 给定可用宽度是否还值得在行内铺选项方块。
bool showBitmaskInlinePreview(double availableWidth) =>
    availableWidth >= bitmaskInlinePreviewMinWidth;

/// 选项方块（位掩码位 / 枚举项）的配色。
///
/// 踩过的坑：浅色主题的 `FrostedGlassTheme.controlBackground` 是 black 8%，
/// 对它调用 `withValues(alpha: 0.45)` 是**覆盖** alpha 而非按比例缩放，
/// 于是白色弹窗上出现 black 45% 的中灰块；再叠上深色名称和次级灰序号，
/// 就成了「灰底灰字」，序号几乎看不见。这里按主题显式给不透明实色，
/// 保证方块与弹窗有层次、文字与底色有足够对比度。
class OptionChipPalette {
  final Color background;
  final Color border;
  final Color label;
  final Color code;

  const OptionChipPalette({
    required this.background,
    required this.border,
    required this.label,
    required this.code,
  });
}

OptionChipPalette optionChipPalette({
  required bool isDark,
  required bool checked,
}) {
  if (isDark) {
    return checked
        ? const OptionChipPalette(
            background: Color(0xFF173A5E),
            border: Color(0xFF64B5FF),
            label: Color(0xFFDCEEFF),
            code: Color(0xFFA6C8EA),
          )
        : const OptionChipPalette(
            background: Color(0xFF1C2936),
            border: Color(0x33FFFFFF),
            label: Color(0xFFF2F7FA),
            code: Color(0xFFB4C2D0),
          );
  }
  return checked
      ? const OptionChipPalette(
          background: Color(0xFFE4F0FF),
          border: Color(0xFF2F7DE1),
          label: Color(0xFF0B4F9E),
          code: Color(0xFF3B6AA5),
        )
      : const OptionChipPalette(
          background: Color(0xFFF3F6FA),
          border: Color(0xFFD3DCE6),
          label: Color(0xFF1A1A1A),
          code: Color(0xFF566273),
        );
}

/// 参数名 monospace 标签：浅色用浅灰蓝底 + 深灰蓝字，暗色用略亮于面板的实色 + 浅字。
Color parameterNameChipBackground(bool isDark) =>
    isDark ? const Color(0xFF33404E) : const Color(0xFFE7ECF3);

Color parameterNameChipText(bool isDark) =>
    isDark ? const Color(0xFFD6E4F0) : const Color(0xFF3C4A59);

/// 参数输入组件
/// 根据参数类型自动选择控件：下拉框（枚举）、复选框组（位掩码）或普通输入框
class ParameterInputWidget extends StatefulWidget {
  final String paramName;
  final double paramValue;
  final ParameterMetadata? metadata;
  final ValueChanged<double> onChanged;
  final bool enabled;

  /// MAV_TYPE，用于从 catalog 取该机型的权威枚举。
  /// 不传时 catalog 只用 `_default`（三机型一致）的参数，避免串机型。
  final int? mavType;

  const ParameterInputWidget({
    super.key,
    required this.paramName,
    required this.paramValue,
    this.metadata,
    required this.onChanged,
    this.enabled = true,
    this.mavType,
  });

  @override
  State<ParameterInputWidget> createState() => ParameterInputWidgetState();
}

class ParameterInputWidgetState extends State<ParameterInputWidget> {
  late double _currentValue;
  // 位掩码复选框状态。不能声明为 late：元数据是异步加载的，首屏 metadata
  // 可能为 null（此时渲染普通输入框），加载完成后控件形态才切换成复选框组；
  // 若 late 未初始化就在切换时读取，会直接抛 LateInitializationError。
  Map<int, bool> _bitmaskStates = {};
  TextEditingController? _textController; // 文本输入框控制器
  FocusNode? _focusNode; // 焦点节点，用于检测输入框是否正在编辑
  TextEditingController? _bitmaskTextController; // 位掩码直接输入框
  FocusNode? _bitmaskFocusNode;

  @override
  void initState() {
    super.initState();
    _currentValue = widget.paramValue;
    _initializeBitmaskStates();
    _textController = TextEditingController(
      text: _formatParameterValue(_currentValue),
    );
    _focusNode = FocusNode();
    _bitmaskTextController = TextEditingController(
      text: _formatParameterValue(_currentValue),
    );
    _bitmaskFocusNode = FocusNode();
  }

  @override
  void didUpdateWidget(ParameterInputWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    // 元数据异步就绪（null -> 枚举/位掩码）时，控件形态会变，需要按新的
    // 选项表重建复选框状态。只比较选项数量，避免翻译/描述刷新或父级频繁
    // 重建时反复覆盖用户刚勾选的位。
    final oldBitmaskCount = oldWidget.metadata?.bitmaskOptions?.length ?? 0;
    final newBitmaskCount = widget.metadata?.bitmaskOptions?.length ?? 0;
    final oldEnumCount = oldWidget.metadata?.enumValues?.length ?? 0;
    final newEnumCount = widget.metadata?.enumValues?.length ?? 0;
    if (oldBitmaskCount != newBitmaskCount || oldEnumCount != newEnumCount) {
      _initializeBitmaskStates();
    }

    if (oldWidget.paramValue != widget.paramValue) {
      _currentValue = widget.paramValue;
      _initializeBitmaskStates();
      // 更新文本控制器值（仅在输入框没有焦点时更新，避免覆盖用户正在输入的内容）
      if (_textController != null &&
          _focusNode != null &&
          !_focusNode!.hasFocus) {
        final newText = _formatParameterValue(_currentValue);
        if (_textController!.text != newText) {
          _textController!.text = newText;
        }
      }
      if (_bitmaskTextController != null &&
          _bitmaskFocusNode != null &&
          !_bitmaskFocusNode!.hasFocus) {
        final newText = _formatParameterValue(_currentValue);
        if (_bitmaskTextController!.text != newText) {
          _bitmaskTextController!.text = newText;
        }
      }
    }
  }

  @override
  void dispose() {
    _textController?.dispose();
    _focusNode?.dispose();
    _bitmaskTextController?.dispose();
    _bitmaskFocusNode?.dispose();
    super.dispose();
  }

  /// 初始化位掩码状态
  void _initializeBitmaskStates() {
    if (widget.metadata?.bitmaskOptions != null) {
      _bitmaskStates = {};
      for (final option in widget.metadata!.bitmaskOptions!) {
        // 检查该位是否被设置
        final bitValue = (_currentValue.toInt() >> option.bit) & 1;
        _bitmaskStates[option.bit] = bitValue == 1;
      }
    }
  }

  /// 构建输入控件
  @override
  Widget build(BuildContext context) {
    // 优先检查是否有枚举值
    final enumValues = _resolveEnumValues();
    if (enumValues != null && enumValues.isNotEmpty) {
      return _buildEnumDropdown(enumValues);
    }

    // 检查是否有位掩码选项
    if (widget.metadata?.bitmaskOptions != null &&
        widget.metadata!.bitmaskOptions!.isNotEmpty) {
      return _buildBitmaskCheckboxes();
    }

    // 默认使用普通输入框
    return _buildTextField();
  }

  /// 枚举项超过这个数量就改用「搜索 + 宽弹窗网格」。
  /// 少量选项仍用下拉框，避免为了 3 个值也多点一次弹窗。
  static const int enumGridThreshold = 12;

  /// 枚举来源：catalog 优先（按机型、英文原文），否则用元数据。
  ///
  /// 元数据的 enumValues 在传入前已被本地化（`_applyLocalization` 用旧表覆盖），
  /// 直接拿来按英文查词典永远不命中，所以这里必须换成 catalog 的英文原文。
  Map<int, String>? _resolveEnumValues() {
    final catalogOptions =
        ApEnumCatalogService.instance.options(widget.paramName, mavType: widget.mavType);
    if (catalogOptions != null && catalogOptions.isNotEmpty) {
      return {for (final o in catalogOptions) o.code: o.en};
    }
    final meta = widget.metadata?.enumValues;
    return (meta == null || meta.isEmpty) ? null : meta;
  }

  /// 构建枚举控件：小枚举下拉，大枚举（RC1_OPTION 134 项等）走网格弹窗
  Widget _buildEnumDropdown(Map<int, String> enumValues) {
    if (enumValues.length > enumGridThreshold) {
      return _buildEnumGridTrigger(enumValues);
    }
    return _buildSmallEnumDropdown(enumValues);
  }

  /// 当前值对应的枚举 key；值不在列表里时回退到第一项（与原下拉框一致）
  int _selectedEnumCode(Map<int, String> enumValues) {
    final current = _currentValue.toInt();
    return enumValues.containsKey(current) ? current : enumValues.keys.first;
  }

  /// 单条枚举选项翻译（行内触发器只查当前项，避免每次 build 查上百次）
  String _translatedEnumLabel(int code, String original, Locale locale) {
    // 按英文词查词典：同一 code 在 Plane/Copter 下含义不同，只有「英文→中文」的
    // 映射是机型无关的；参数名维度的旧表会串机型，仅作兜底。
    if (locale.languageCode.toLowerCase().startsWith('zh')) {
      final zh = ApEnumCatalogService.instance.zhOf(original);
      if (zh != null && zh.isNotEmpty) return zh;
    }
    // 枚举已来自 catalog（英文原文可信）时，不回退按参数名索引的旧表：
    // 那张表跨机型会串（Plane 1=RTL 与 Copter 1=Land），错中文比英文危险。
    if (ApEnumCatalogService.instance.hasParam(widget.paramName)) {
      return original;
    }
    return ParameterTranslationService.instance.getOptionValueTranslation(
          widget.paramName,
          code.toString(),
          locale,
        ) ??
        original;
  }

  /// 全量枚举选项翻译表，弹窗打开时算一次，搜索过滤不再重复查翻译
  Map<int, String> _translatedEnumLabels(
    Map<int, String> enumValues,
    Locale locale,
  ) {
    return <int, String>{
      for (final entry in enumValues.entries)
        entry.key:
            _translatedEnumLabel(entry.key, entry.value, locale),
    };
  }

  /// 参数名/说明的本地化（位掩码与枚举弹窗共用）
  String? _localizedParameterText(
    String? raw,
    Locale locale, {
    bool isDisplayName = false,
  }) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return ParameterTranslationService.instance.getTranslation(
          widget.paramName,
          trimmed,
          locale,
          isDisplayName: isDisplayName,
        ) ??
        trimmed;
  }

  String _parameterDialogTitle(Locale locale) =>
      _localizedParameterText(widget.metadata?.displayName, locale,
          isDisplayName: true) ??
      widget.paramName;

  String? _parameterDialogDescription(Locale locale) =>
      _localizedParameterText(widget.metadata?.description, locale);

  /// 大枚举的行内触发器：仍只占一行，点击展开宽弹窗网格
  Widget _buildEnumGridTrigger(Map<int, String> enumValues) {
    final glass = FrostedGlassTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final locale = Localizations.localeOf(context);
    final selectedCode = _selectedEnumCode(enumValues);
    final label = _translatedEnumLabel(
      selectedCode,
      enumValues[selectedCode] ?? '',
      locale,
    );

    return InkWell(
      onTap: widget.enabled ? () => _showEnumDialog(enumValues) : null,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          // 黑色UI下控件本体背景不要透明
          color: isDark
              ? AppTheme.darkDropdownFieldBackground
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: glass.panelBorder.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$selectedCode: $label',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: glass.textPrimary, fontSize: 13),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${enumValues.length}',
              style: TextStyle(color: glass.textSecondary, fontSize: 11),
            ),
            Icon(
              Icons.grid_view_outlined,
              size: 16,
              color: glass.textSecondary,
            ),
          ],
        ),
      ),
    );
  }

  /// 少量枚举沿用原生下拉框
  Widget _buildSmallEnumDropdown(Map<int, String> enumValues) {
    final glass = FrostedGlassTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final locale = Localizations.localeOf(context);
    final selectedCode = _selectedEnumCode(enumValues);

    String translatedText(int key, String originalValue) =>
        _translatedEnumLabel(key, originalValue, locale);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color:
            isDark ? AppTheme.darkDropdownFieldBackground : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: glass.panelBorder.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: DropdownButton<int>(
        value: selectedCode,
        isExpanded: true,
        isDense: true,
        underline: const SizedBox.shrink(),
        style: TextStyle(
          color: glass.textPrimary,
          fontSize: 13,
        ),
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        menuMaxHeight: 400,
        items: enumValues.entries.map((entry) {
          return DropdownMenuItem<int>(
            value: entry.key,
            child: Container(
              constraints: const BoxConstraints(minHeight: 32),
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '${entry.key}: ${translatedText(entry.key, entry.value)}',
                style: TextStyle(color: glass.textPrimary, fontSize: 13),
                maxLines: 2,
                overflow: TextOverflow.visible,
              ),
            ),
          );
        }).toList(),
        onChanged: widget.enabled
            ? (int? newCode) {
                if (newCode != null && newCode != selectedCode) {
                  setState(() {
                    _currentValue = newCode.toDouble();
                  });
                  widget.onChanged(_currentValue);
                }
              }
            : null,
        selectedItemBuilder: (context) {
          return enumValues.entries.map((entry) {
            return Text(
              '${entry.key}: ${translatedText(entry.key, entry.value)}',
              style: TextStyle(color: glass.textPrimary, fontSize: 13),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            );
          }).toList();
        },
      ),
    );
  }

  /// 根据输入的整数值更新位掩码状态并通知外部。[syncText] 为 true 时同步输入框显示（如提交时归一化显示）。
  void _applyBitmaskFromInt(int value, {bool syncText = false}) {
    if (widget.metadata?.bitmaskOptions == null) return;
    value = value.clamp(0, 0x7FFFFFFF);
    for (final option in widget.metadata!.bitmaskOptions!) {
      _bitmaskStates[option.bit] = (value >> option.bit) & 1 == 1;
    }
    _updateBitmaskValue();
    if (syncText && _bitmaskTextController != null) {
      _bitmaskTextController!.text = _formatParameterValue(_currentValue);
    }
  }

  /// 构建位掩码控件。
  ///
  /// 宽度够（≥ [bitmaskInlinePreviewMinWidth]）时行内铺紧凑 chip 预览；
  /// 宽度不足时只渲染一行触发器，选项一律进弹窗。窄列硬铺方块会把参数行
  /// 撑高十几行，非常难看。
  Widget _buildBitmaskCheckboxes() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        // 无界宽度（外层直接塞进 Row/Center 等）按宽屏处理，避免误判
        if (!width.isFinite || showBitmaskInlinePreview(width)) {
          return _buildBitmaskInlineEditor();
        }
        return _buildBitmaskCompactTrigger();
      },
    );
  }

  /// 窄列触发器：一行显示「当前值 + 已勾选项名」，点整块打开网格弹窗。
  ///
  /// 与 [_buildEnumGridTrigger] 同款外观，保证窄屏下位掩码和枚举长一个样。
  Widget _buildBitmaskCompactTrigger() {
    final glass = FrostedGlassTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final locale = Localizations.localeOf(context);
    final options = widget.metadata!.bitmaskOptions!;
    final translationService = ParameterTranslationService.instance;

    final checkedOptions = options
        .where((option) => _bitmaskStates[option.bit] ?? false)
        .toList();
    final value = _currentValue.toInt();

    // 只取前 2 个已勾选项名做单行摘要，其余用省略号；名称过长由
    // Text 的 ellipsis 兜住，绝不换行。
    final previewLabels = checkedOptions.take(2).map((option) {
      return translationService.getBitmaskOptionTranslation(
            widget.paramName,
            option.bit,
            option.description,
            locale,
          ) ??
          option.description;
    }).toList();
    final summary = StringBuffer('$value');
    if (previewLabels.isNotEmpty) {
      summary.write('  ${previewLabels.join(' · ')}');
      if (checkedOptions.length > previewLabels.length) summary.write(' …');
    }

    return Tooltip(
      message: '${widget.paramName} = $value',
      child: InkWell(
        onTap: widget.enabled ? _showBitmaskDialog : null,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: isDark
                ? AppTheme.darkDropdownFieldBackground
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: glass.panelBorder.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  summary.toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${checkedOptions.length}/${options.length}',
                style: TextStyle(color: glass.textSecondary, fontSize: 11),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.grid_view_outlined,
                size: 16,
                color: glass.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 宽列：当前值 + 直接输入框 + chip 预览
  Widget _buildBitmaskInlineEditor() {
    final glass = FrostedGlassTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context)!;
    final bitmaskOptions = widget.metadata!.bitmaskOptions!;
    final locale = Localizations.localeOf(context);
    final translationService = ParameterTranslationService.instance;

    String labelOf(BitmaskOption option) =>
        translationService.getBitmaskOptionTranslation(
          widget.paramName,
          option.bit,
          option.description,
          locale,
        ) ??
        option.description;

    // 优先展示已勾选的位；一个都没勾时展示前 3 个。行内只做预览，
    // 完整网格在弹窗里，避免参数列表一行被 32 个复选框撑高。
    final checkedOptions = bitmaskOptions
        .where((option) => _bitmaskStates[option.bit] ?? false)
        .toList();
    final previewOptions = (checkedOptions.isNotEmpty
            ? checkedOptions
            : bitmaskOptions.take(3).toList())
        .take(4)
        .toList();
    final remainingCount = bitmaskOptions.length - previewOptions.length;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: glass.panelBorder.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 显示当前位掩码值 + 右侧直接输入框
          Row(
            children: [
              Expanded(
                child: Text(
                  '${l10n.parameterValue}: ${_currentValue.toInt()} (0b${_currentValue.toInt().toRadixString(2)})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: glass.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ),
              // 勾选框右侧的数值输入框，方便直接输入
              SizedBox(
                width: 72,
                child: TextField(
                  controller: _bitmaskTextController,
                  focusNode: _bitmaskFocusNode,
                  enabled: widget.enabled,
                  style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                      borderSide: BorderSide(
                          color: glass.panelBorder.withValues(alpha: 0.5)),
                    ),
                    filled: isDark,
                    fillColor:
                        isDark ? AppTheme.darkDropdownFieldBackground : null,
                  ),
                  keyboardType: TextInputType.number,
                  onChanged: (value) {
                    final parsed = int.tryParse(value.trim());
                    if (parsed != null && parsed >= 0) {
                      setState(() => _applyBitmaskFromInt(parsed));
                    }
                  },
                  onSubmitted: (value) {
                    final parsed = int.tryParse(value.trim());
                    if (parsed != null && parsed >= 0) {
                      setState(
                          () => _applyBitmaskFromInt(parsed, syncText: true));
                    }
                  },
                ),
              ),
              if (widget.enabled) ...[
                const SizedBox(width: 4),
                TextButton(
                  onPressed: () {
                    // 展开/折叠复选框
                    _showBitmaskDialog();
                  },
                  style: TextButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: const Size(0, 24),
                  ),
                  child: Text(
                    l10n.edit,
                    style: const TextStyle(fontSize: 11, color: Colors.blue),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          // 紧凑 chip 预览：整块点击即展开完整网格弹窗
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.enabled ? _showBitmaskDialog : null,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final option in previewOptions)
                  _buildOptionChip(
                    code: option.bit,
                    label: labelOf(option),
                    checked: _bitmaskStates[option.bit] ?? false,
                    isDark: isDark,
                    compact: true,
                  ),
                if (remainingCount > 0)
                  Text(
                    '${l10n.options}: +$remainingCount',
                    style: const TextStyle(fontSize: AgcType.micro, color: Colors.blue),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 选项方块（编号 + 名称，整块可点，选中时蓝色高亮）
  ///
  /// 位掩码与枚举网格共用。[compact] 用于参数列表里的行内预览（更小、
  /// 不可点，由外层 GestureDetector 统一打开弹窗）；弹窗里传固定 [width]
  /// 做等宽网格。名称过长会截断，悬停/长按由 Tooltip 显示全称。
  Widget _buildOptionChip({
    required int code,
    required String label,
    required bool checked,
    required bool isDark,
    required bool compact,
    bool enabled = true,
    double? width,
    VoidCallback? onTap,
  }) {
    final palette = optionChipPalette(isDark: isDark, checked: checked);
    final horizontalPadding = compact ? 8.0 : 10.0;

    final chip = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: width,
      // 行内 chip 没有固定宽度，必须给 Row 一个有界上界，
      // 否则 Flexible 在 unbounded 约束下会报错。
      constraints: BoxConstraints(maxWidth: width ?? 180),
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: compact ? 5 : 9,
      ),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(compact ? 6 : 8),
        border: Border.all(color: palette.border, width: checked ? 1.5 : 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$code',
            style: TextStyle(
              color: palette.code,
              fontSize: compact ? 10 : 11,
            ),
          ),
          const SizedBox(width: 8),
          // 由 Flexible 按 Row 的实际剩余宽度约束标题，编号位数和
          // 勾选图标占多少都自动让位，不会再把方块撑溢出。
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.label,
                fontSize: compact ? 11 : 13,
                fontWeight: checked ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
          if (checked) ...[
            const SizedBox(width: 4),
            Icon(Icons.check,
                size: compact ? 12 : 14, color: palette.border),
          ],
        ],
      ),
    );

    final content = onTap == null
        ? (enabled ? chip : Opacity(opacity: 0.55, child: chip))
        : InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(compact ? 6 : 8),
            child: chip,
          );
    return Tooltip(
      message: '$code: $label',
      child: content,
    );
  }

  /// 竞品式位掩码编辑弹窗：宽弹窗 + 按屏宽自适应列数的紧凑网格。
  ///
  /// 之前是单列 N 行 CheckboxListTile，文字挤在左侧、复选框贴最右，
  /// 宽屏下大片空白且需要滚动 32 行；现在按可用宽度排 2–6 列，
  /// 整块可点，窄屏自动降到 1–2 列，手机端同样可用。
  void _showBitmaskDialog() {
    final metadata = widget.metadata;
    final bitmaskOptions = metadata?.bitmaskOptions;
    if (bitmaskOptions == null || bitmaskOptions.isEmpty) return;

    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context);
    final translationService = ParameterTranslationService.instance;

    final dialogTitle = _parameterDialogTitle(locale);
    final dialogDescription = _parameterDialogDescription(locale);
    final labels = <int, String>{
      for (final option in bitmaskOptions)
        option.bit: translationService.getBitmaskOptionTranslation(
              widget.paramName,
              option.bit,
              option.description,
              locale,
            ) ??
            option.description,
    };

    // 弹窗内使用本地状态副本；勾选时也同步主 widget，保证行内预览刷新。
    final dialogStates = Map<int, bool>.from(_bitmaskStates);

    showDialog<void>(
      context: context,
      barrierDismissible: true, // 点击外部关闭，提高老设备可用性
      builder: (dialogContext) {
        bool editingValue = false;
        // 编辑框用 TextFormField 自带的控制器，避免在 route 退出动画
        // 结束前 dispose 外部控制器导致 "used after being disposed"。
        String editingText = _currentValue.toInt().toString();

        return StatefulBuilder(
          builder: (context, setDialogState) {
            final glass = FrostedGlassTheme.of(context);
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final screenSize = MediaQuery.sizeOf(context);
            final isNarrow = screenSize.width <= 600;
            final dialogWidth = isNarrow
                ? (screenSize.width - 24).clamp(0.0, 600.0)
                : math.min(screenSize.width * 0.86, 980.0);
            final maxDialogHeight = screenSize.height * 0.86;
            final defaultValue = metadata?.defaultValue?.toInt();

            void applyIntValue(int value) {
              value = value.clamp(0, 0x7FFFFFFF);
              if (mounted) {
                setState(() => _applyBitmaskFromInt(value, syncText: true));
              } else {
                _applyBitmaskFromInt(value, syncText: true);
              }
              for (final option in bitmaskOptions) {
                dialogStates[option.bit] = (value >> option.bit) & 1 == 1;
              }
              editingText = _currentValue.toInt().toString();
              setDialogState(() {});
            }

            void toggleBit(BitmaskOption option) {
              final next = !(dialogStates[option.bit] ?? false);
              dialogStates[option.bit] = next;
              _bitmaskStates[option.bit] = next;
              if (mounted) {
                setState(_updateBitmaskValue);
              } else {
                _updateBitmaskValue();
              }
              editingText = _currentValue.toInt().toString();
              setDialogState(() {});
            }

            final checkedCount =
                dialogStates.values.where((selected) => selected).length;

            return Dialog(
              backgroundColor: glass.panelBackground,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AgcRadius.lg),
              ),
              insetPadding: EdgeInsets.symmetric(
                horizontal: isNarrow ? 12 : 24,
                vertical: 24,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: dialogWidth,
                  maxHeight: maxDialogHeight,
                ),
                child: SizedBox(
                  width: dialogWidth,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 18, 16, 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 标题行：参数中文名 + 参数名标签，右侧当前值/编辑/关闭
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 10,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    dialogTitle,
                                    style: TextStyle(
                                      color: glass.textPrimary,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color:
                                          parameterNameChipBackground(isDark),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      widget.paramName,
                                      style: TextStyle(
                                        color: parameterNameChipText(isDark),
                                        fontSize: 11,
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (editingValue)
                              SizedBox(
                                width: 88,
                                height: 30,
                                child: TextFormField(
                                  initialValue: editingText,
                                  autofocus: true,
                                  keyboardType: TextInputType.number,
                                  style: TextStyle(
                                    color: glass.textPrimary,
                                    fontSize: AgcType.bodySmall,
                                  ),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    contentPadding:
                                        const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 6),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                                    ),
                                  ),
                                  onChanged: (text) => editingText = text,
                                  onEditingComplete: () {
                                    final parsed =
                                        int.tryParse(editingText.trim());
                                    if (parsed != null && parsed >= 0) {
                                      applyIntValue(parsed);
                                    }
                                    setDialogState(
                                        () => editingValue = false);
                                  },
                                ),
                              )
                            else
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${l10n.parameterValue}: ${_currentValue.toInt()}',
                                  style: TextStyle(
                                    color: glass.textSecondary,
                                    fontSize: AgcType.bodySmall,
                                  ),
                                ),
                              ),
                            IconButton(
                              icon: Icon(
                                editingValue
                                    ? Icons.check_outlined
                                    : Icons.edit_outlined,
                                size: 16,
                              ),
                              color: glass.textSecondary,
                              tooltip: l10n.edit,
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                  minWidth: 28, minHeight: 28),
                              onPressed: () {
                                if (editingValue) {
                                  final parsed =
                                      int.tryParse(editingText.trim());
                                  if (parsed != null && parsed >= 0) {
                                    applyIntValue(parsed);
                                  }
                                } else {
                                  editingText =
                                      _currentValue.toInt().toString();
                                }
                                setDialogState(
                                    () => editingValue = !editingValue);
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              color: glass.textSecondary,
                              tooltip: l10n.close,
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                  minWidth: 28, minHeight: 28),
                              onPressed: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                        if (dialogDescription != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            dialogDescription,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: glass.textSecondary,
                              fontSize: AgcType.bodySmall,
                              height: 1.35,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Divider(
                          height: 1,
                          color: glass.panelBorder.withValues(alpha: 0.18),
                        ),
                        const SizedBox(height: 12),
                        Flexible(
                          child: SingleChildScrollView(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                const spacing = 8.0;
                                const minChipWidth = 150.0;
                                final chipWidth = bitmaskChipWidth(
                                  constraints.maxWidth,
                                  minChipWidth: minChipWidth,
                                  spacing: spacing,
                                );
                                return Wrap(
                                  spacing: spacing,
                                  runSpacing: spacing,
                                  children: [
                                    for (final option in bitmaskOptions)
                                      _buildOptionChip(
                                        code: option.bit,
                                        label: labels[option.bit] ??
                                            option.description,
                                        checked:
                                            dialogStates[option.bit] ?? false,
                                        isDark: isDark,
                                        compact: false,
                                        enabled: widget.enabled,
                                        width: chipWidth,
                                        onTap: widget.enabled
                                            ? () => toggleBit(option)
                                            : null,
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: widget.enabled
                                  ? () => applyIntValue(defaultValue ?? 0)
                                  : null,
                              icon: Icon(
                                defaultValue != null
                                    ? Icons.restart_alt
                                    : Icons.clear_all,
                                size: 16,
                              ),
                              label: Text(
                                defaultValue != null
                                    ? l10n.restoreDefault
                                    : l10n.clearAll,
                                style: const TextStyle(fontSize: AgcType.bodySmall),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '$checkedCount / ${bitmaskOptions.length}',
                              style: TextStyle(
                                color: glass.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(width: 12),
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: Text(
                                l10n.close,
                                style: const TextStyle(fontSize: AgcType.bodySmall),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// 大枚举宽弹窗：搜索框 + 自适应列数网格，点击某项即选中并关闭。
  ///
  /// RC1_OPTION 有 134 项、SERIAL1_PROTOCOL 48 项，原生下拉框只能一屏看
  /// 十几项且不能搜；这里复用位掩码弹窗的宽弹窗 + 等宽网格，额外加
  /// 「按编号/名称搜索」和「打开时自动滚到当前选中项」。
  void _showEnumDialog(Map<int, String> enumValues) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context);
    final labels = _translatedEnumLabels(enumValues, locale);
    final entries = enumValues.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    // 控制器一律交给控件自己管理：弹窗关闭时 route 还在播退出动画，
    // 若在 showDialog().then 里 dispose，框架会拿已销毁的 controller
    // 重建部件并抛 "used after being disposed"。
    final selectedItemKey = GlobalKey();
    final dialogTitle = _parameterDialogTitle(locale);
    final dialogDescription = _parameterDialogDescription(locale);
    final initialCode = _selectedEnumCode(enumValues);
    final defaultCode = widget.metadata?.defaultValue?.toInt();
    final canRestoreDefault =
        defaultCode != null && enumValues.containsKey(defaultCode);
    String query = '';
    bool scrolledToSelection = false;

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final glass = FrostedGlassTheme.of(context);
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final screenSize = MediaQuery.sizeOf(context);
          final isNarrow = screenSize.width <= 600;
          final dialogWidth = isNarrow
              ? (screenSize.width - 24).clamp(0.0, 600.0)
              : math.min(screenSize.width * 0.86, 980.0);
          final maxDialogHeight = screenSize.height * 0.86;

          void selectCode(int code) {
            if (code != _currentValue.toInt()) {
              if (mounted) {
                setState(() => _currentValue = code.toDouble());
              } else {
                _currentValue = code.toDouble();
              }
              widget.onChanged(_currentValue);
            }
            Navigator.pop(context);
          }

          final filtered = query.isEmpty
              ? entries
              : entries.where((entry) {
                  final q = query.toLowerCase();
                  return entry.key.toString().contains(q) ||
                      (labels[entry.key] ?? '').toLowerCase().contains(q) ||
                      entry.value.toLowerCase().contains(q);
                }).toList();
          final selectedIndex =
              filtered.indexWhere((entry) => entry.key == initialCode);

          return Dialog(
            backgroundColor: glass.panelBackground,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AgcRadius.lg),
            ),
            insetPadding: EdgeInsets.symmetric(
              horizontal: isNarrow ? 12 : 24,
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: dialogWidth,
                maxHeight: maxDialogHeight,
              ),
              child: SizedBox(
                width: dialogWidth,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 16, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  dialogTitle,
                                  style: TextStyle(
                                    color: glass.textPrimary,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color:
                                        parameterNameChipBackground(isDark),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    widget.paramName,
                                    style: TextStyle(
                                      color: parameterNameChipText(isDark),
                                      fontSize: 11,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '${l10n.parameterValue}: ${_currentValue.toInt()}',
                              style: TextStyle(
                                color: glass.textSecondary,
                                fontSize: AgcType.bodySmall,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            color: glass.textSecondary,
                            tooltip: l10n.close,
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                                minWidth: 28, minHeight: 28),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                      if (dialogDescription != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          dialogDescription,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: glass.textSecondary,
                            fontSize: AgcType.bodySmall,
                            height: 1.35,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Divider(
                        height: 1,
                        color: glass.panelBorder.withValues(alpha: 0.18),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        enabled: widget.enabled,
                        onChanged: (value) =>
                            setDialogState(() => query = value.trim()),
                        style: TextStyle(
                          color: glass.textPrimary,
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: l10n.search,
                          hintStyle: TextStyle(
                            color: glass.textSecondary,
                            fontSize: AgcType.bodySmall,
                          ),
                          prefixIcon: Icon(
                            Icons.search,
                            size: 16,
                            color: glass.textSecondary,
                          ),
                          prefixIconConstraints: const BoxConstraints(
                              minWidth: 32, minHeight: 32),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AgcRadius.sm),
                          ),
                          filled: isDark,
                          fillColor: isDark
                              ? AppTheme.darkDropdownFieldBackground
                              : null,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Flexible(
                        child: SingleChildScrollView(
                          child: filtered.isEmpty
                              ? Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 36),
                                  child: Center(
                                    child: Text(
                                      l10n.noMatchingParametersFound,
                                      style: TextStyle(
                                        color: glass.textSecondary,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                )
                              : LayoutBuilder(
                                  builder: (context, constraints) {
                                    const spacing = 8.0;
                                    const minChipWidth = 150.0;
                                    final chipWidth = bitmaskChipWidth(
                                      constraints.maxWidth,
                                      minChipWidth: minChipWidth,
                                      spacing: spacing,
                                    );
                                    // 134 项时当前值可能在很后面；用 GlobalKey
                                    // 精确定位，不按估算行高硬算滚动位置。
                                    if (!scrolledToSelection &&
                                        selectedIndex > 0) {
                                      scrolledToSelection = true;
                                      WidgetsBinding.instance
                                          .addPostFrameCallback((_) {
                                        final target =
                                            selectedItemKey.currentContext;
                                        if (target != null) {
                                          Scrollable.ensureVisible(
                                            target,
                                            alignment: 0.3,
                                          );
                                        }
                                      });
                                    }

                                    Widget buildChip(
                                        MapEntry<int, String> entry) {
                                      final chip = _buildOptionChip(
                                        code: entry.key,
                                        label:
                                            labels[entry.key] ?? entry.value,
                                        checked: entry.key == initialCode,
                                        isDark: isDark,
                                        compact: false,
                                        enabled: widget.enabled,
                                        width: chipWidth,
                                        onTap: widget.enabled
                                            ? () => selectCode(entry.key)
                                            : null,
                                      );
                                      return entry.key == initialCode
                                          ? KeyedSubtree(
                                              key: selectedItemKey,
                                              child: chip,
                                            )
                                          : chip;
                                    }

                                    return Wrap(
                                      spacing: spacing,
                                      runSpacing: spacing,
                                      children: [
                                        for (final entry in filtered)
                                          buildChip(entry),
                                      ],
                                    );
                                  },
                                ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (canRestoreDefault)
                            TextButton.icon(
                              onPressed: widget.enabled
                                  ? () => selectCode(defaultCode)
                                  : null,
                              icon: const Icon(Icons.restart_alt, size: 16),
                              label: Text(
                                l10n.restoreDefault,
                                style: const TextStyle(fontSize: AgcType.bodySmall),
                              ),
                            ),
                          const Spacer(),
                          Text(
                            '${filtered.length} / ${entries.length}',
                            style: TextStyle(
                              color: glass.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(width: 12),
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: Text(
                              l10n.close,
                              style: const TextStyle(fontSize: AgcType.bodySmall),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 更新位掩码值
  void _updateBitmaskValue() {
    int newValue = 0;
    for (final entry in _bitmaskStates.entries) {
      if (entry.value) {
        newValue |= (1 << entry.key);
      }
    }
    _currentValue = newValue.toDouble();
    if (_bitmaskTextController != null &&
        !(_bitmaskFocusNode?.hasFocus ?? false)) {
      _bitmaskTextController!.text = _formatParameterValue(_currentValue);
    }
    widget.onChanged(_currentValue);
  }

  /// 构建普通文本输入框
  Widget _buildTextField() {
    final glass = FrostedGlassTheme.of(context);
    // 如果控制器未初始化，初始化它
    _textController ??= TextEditingController(
      text: _formatParameterValue(_currentValue),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: glass.panelBorder.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: TextField(
        controller: _textController,
        focusNode: _focusNode,
        enabled: widget.enabled,
        style: TextStyle(color: glass.textPrimary, fontSize: 13),
        decoration: const InputDecoration(
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.zero,
          filled: false,
        ),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        // 确保支持删除键（Windows端）
        enableInteractiveSelection: true,
        // 允许选择和删除文本
        textInputAction: TextInputAction.done,
        onChanged: (value) {
          final newValue = double.tryParse(value);
          if (newValue != null) {
            _currentValue = newValue;
            // 立即调用onChanged，确保值被同步到外部
            widget.onChanged(_currentValue);
          }
        },
        onSubmitted: (value) {
          final newValue = double.tryParse(value);
          if (newValue != null) {
            _currentValue = newValue;
            widget.onChanged(_currentValue);
          }
        },
        // 当输入框失去焦点时，也确保值被同步
        onEditingComplete: () {
          final value = _textController?.text ?? '';
          final newValue = double.tryParse(value);
          if (newValue != null && newValue != _currentValue) {
            _currentValue = newValue;
            widget.onChanged(_currentValue);
          }
        },
      ),
    );
  }

  /// 格式化参数值
  String _formatParameterValue(double value) {
    // 如果是整数，显示为整数
    if (value == value.toInt()) {
      return value.toInt().toString();
    }
    // 否则显示小数，去掉末尾的0
    return value.toString().replaceAll(RegExp(r'\.?0+$'), '');
  }

  /// 获取当前输入的值（用于外部访问）
  /// 对于文本输入框，从文本控制器中解析；对于位掩码，若正在编辑输入框则从输入框解析；否则返回_currentValue
  double getCurrentValue() {
    // 如果是文本输入框且有焦点，从文本控制器中解析最新值
    if (_textController != null && _focusNode != null && _focusNode!.hasFocus) {
      final textValue = _textController!.text.trim();
      if (textValue.isNotEmpty) {
        final parsedValue = double.tryParse(textValue);
        if (parsedValue != null) {
          return parsedValue;
        }
      }
    }
    // 位掩码且正在编辑右侧输入框时，从输入框解析
    if (widget.metadata?.bitmaskOptions != null &&
        _bitmaskTextController != null &&
        _bitmaskFocusNode != null &&
        _bitmaskFocusNode!.hasFocus) {
      final textValue = _bitmaskTextController!.text.trim();
      if (textValue.isNotEmpty) {
        final parsedValue = int.tryParse(textValue);
        if (parsedValue != null && parsedValue >= 0) {
          return parsedValue.toDouble();
        }
      }
    }
    // 否则返回_currentValue
    return _currentValue;
  }

  /// 重置为指定值（用于重置按钮）
  void resetToValue(double value) {
    setState(() {
      _currentValue = value;
      _initializeBitmaskStates();
      // 更新文本控制器
      final formattedValue = _formatParameterValue(value);
      if (_textController != null) {
        _textController!.text = formattedValue;
      }
      if (_bitmaskTextController != null) {
        _bitmaskTextController!.text = formattedValue;
      }
      // 通知外部值已改变
      widget.onChanged(_currentValue);
    });
  }
}
