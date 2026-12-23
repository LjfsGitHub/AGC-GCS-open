/// 官方 `tabs/osd.html` 里属于 settings API、但生成清单没抓到的设置项。
///
/// `lib/models/inav/inav_osd_settings.dart` 的生成脚本只捞 `data-setting="osd_*"`，
/// 于是 `pilot_name` / `name` 这两个**不带 osd_ 前缀**的字符串设置被漏掉
/// （`tabs/osd.html:82-94`），而它们正是 OSD 上的「飞行员名称 / 飞行器名称」。
///
/// 这个文件是手写补充，不覆盖生成文件；合并后的顺序见 [kInavOsdExtraAnchors]。
library;

import 'inav_osd_settings.dart';

/// 官方 `data-setting="pilot_name"` / `data-setting="name"`。
const List<InavOsdSettingDef> kInavOsdExtraSettings = <InavOsdSettingDef>[
  InavOsdSettingDef(
    name: 'pilot_name',
    en: "Pilot's Name",
    zh: '飞行员名称',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'name',
    en: 'Craft Name',
    zh: '飞行器名称',
    group: InavOsdSettingGroup.pref,
  ),

  // ── DJI HD FPV 块（官方 `tabs/osd.html:284-320`，整块受
  //    `HARDWARE.capabilities.isDjiHdFpv` 门控，`osd.js:2828-2830`）──────
  //
  // 文案取 `locale/zh_CN/messages.json` 的 `osd_dji_*`，去掉了官方的
  // `<i>` / `<span>` 标记（Flutter 侧是纯文本 label）。
  InavOsdSettingDef(
    name: 'dji_esc_temp_source',
    en: 'ESC Temperature Source',
    zh: 'ESC 温度来源',
    group: InavOsdSettingGroup.dji,
  ),
  InavOsdSettingDef(
    name: 'dji_rssi_source',
    en: 'RSSI Source',
    zh: 'RSSI 来源',
    group: InavOsdSettingGroup.dji,
  ),
  // 官方 `osd.html:307` 的 `<select data-setting="osd_speed_source">` 与
  // `:301` 是**同一个** setting（两处一起改）。生成清单里已有该项（`pref` 组），
  // 这里不再登记第二份，改由 `osd_page` 在 DJI 组里引用同一个 def 渲染。
  InavOsdSettingDef(
    name: 'dji_message_speed_source',
    en: '3D Speed Source',
    zh: '3D 速度来源',
    group: InavOsdSettingGroup.dji,
  ),
  InavOsdSettingDef(
    name: 'dji_use_name_for_messages',
    en: 'Use craft name for messages and other elements',
    zh: '使用飞行器名称显示消息和其他元素',
    group: InavOsdSettingGroup.dji,
  ),
  InavOsdSettingDef(
    name: 'dji_use_adjustments',
    en: 'Show adjustments in craft name',
    zh: '在飞行器名称中显示调整',
    group: InavOsdSettingGroup.dji,
  ),
  InavOsdSettingDef(
    name: 'dji_cn_alternating_duration',
    en: 'Craft name alternating duration (1/10 sec)',
    zh: '飞行器名称交替持续时间 (1/10 秒)',
    group: InavOsdSettingGroup.dji,
  ),
];

/// 插入锚点：`null` = 放到该组最前；否则放到指定 setting 之后。
///
/// 官方设置框里三行的顺序是 `pilot_name` → `osd_use_pilot_logo` → `name`
/// （`osd.html:82-94`）。
const Map<String, String?> kInavOsdExtraAnchors = <String, String?>{
  'pilot_name': null,
  'name': 'osd_use_pilot_logo',

  // DJI 块内部顺序按官方 DOM：ESC 温度 → RSSI →（`osd_speed_source` 复用生成
  // 清单里的同名片）→ 3D 速度 → 用飞行器名称 → 显示调整 → 交替时长。
  'dji_esc_temp_source': null,
  'dji_rssi_source': 'dji_esc_temp_source',
  'dji_message_speed_source': 'dji_rssi_source',
  'dji_use_name_for_messages': 'dji_message_speed_source',
  'dji_use_adjustments': 'dji_use_name_for_messages',
  'dji_cn_alternating_duration': 'dji_use_adjustments',
};

/// 文案覆盖：生成清单里 `en`/`zh` 为空、但官方在页面上另有专属 key 的项。
///
/// `osd_speed_source`（`inav_osd_settings.dart` 里 en/zh 都是空串）在官方只以
/// `data-setting` 出现两次（`osd.html:301` / `:307`），显示的**文案**是
/// `osd_dji_GPS_source`（zh_CN：`<i>GPS 速度</i> 来源`）—— 也就是说这一项只属于
/// DJI 块，不该在「偏好设置」里以裸名出现。这里给它补上官方文案。
const Map<String, (String zh, String en)> kInavOsdLabelOverrides =
    <String, (String zh, String en)>{
  'osd_speed_source': ('GPS 速度来源', 'GPS Speed Source'),
};

/// 只出现在 DJI 块里的跨组项：生成清单按出现顺序把它们归到了 `pref`，
/// 页面渲染时要先从 `pref` 剔除，再按官方 DOM 插进 DJI 组。
const Set<String> kInavOsdDjiOnlyNames = <String>{'osd_speed_source'};

/// 把补充项按官方 DOM 顺序并进生成清单。
List<InavOsdSettingDef> mergeInavOsdSettings() {
  final out = List<InavOsdSettingDef>.from(kInavOsdSettings);
  for (final extra in kInavOsdExtraSettings) {
    final anchor = kInavOsdExtraAnchors[extra.name];
    if (anchor == null) {
      out.insert(0, extra);
      continue;
    }
    final at = out.indexWhere((d) => d.name == anchor);
    out.insert(at < 0 ? out.length : at + 1, extra);
  }
  return out;
}
