// 由官方 `tabs/osd.js` 的 `ALL_DISPLAY_GROUPS`（`:929-2000`）机械提取。
// 请勿手改：组内顺序就是官方右侧元素列表的显示顺序。
//
// 组顺序与组标题见 `inav_osd_element_names.dart` 的 `kInavOsdGroups`
// （那份只有组、没有组内顺序），本文件只补「组 → 元素编号列表」。

/// 组 key → 组内元素编号（**官方顺序，不是 id 升序**）。
const Map<String, List<int>> kInavOsdGroupItemOrder = <String, List<int>>{
  'osdGroupGeneral': <int>[
      0, 1, 53, 32, 54, 55, 38, 48, 49, 168, 9, 33, 8, 142, 146, 7, 30,
      24, 34, 27, 167, 127, 29, 104, 106, 124, 136, 137, 143, 129, 119,
      144, 152,
  ],
  'osdGroupTemperature': <int>[
      86, 87, 107, 88, 89, 90, 91, 92, 93, 94, 95,
  ],
  'osdGroupAltitude': <int>[
      15, 25, 26, 120,
  ],
  'osdGroupGForce': <int>[
      100, 101, 102, 103,
  ],
  'osdGroupTimers': <int>[
      28, 5, 6,
  ],
  'osdGroupAttitude': <int>[
      2, 3, 4, 41, 42,
  ],
  'osdGroupCurrentMeter': <int>[
      11, 12, 36, 19, 37, 35, 39, 138,
  ],
  'osdGroupPowerLimits': <int>[
      121, 122, 123,
  ],
  'osdGroupGPS': <int>[
      96, 13, 85, 125, 126, 14, 20, 21, 97, 22, 50, 108, 23, 40, 145,
      31, 46, 47, 51, 52, 140, 150, 151, 141, 163, 164, 165,
  ],
  'osdGroupMapsAndRadars': <int>[
      43, 44, 45, 98, 99, 153,
  ],
  'osdGroupVTX': <int>[
      10, 105,
  ],
  'osdGroupRx': <int>[
      109, 110, 159, 111, 112, 160, 161, 162,
  ],
  'osdGroupSwitchIndicators': <int>[
      130, 131, 132, 133,
  ],
  'osdGroupOSDCustomElements': <int>[
      147, 148, 149, 154, 155, 156, 157, 158,
  ],
  'osdGroupGVars': <int>[
      113, 114, 115, 116,
  ],
  'osdGroupPIDs': <int>[
      128, 16, 17, 18, 56, 57, 58, 59, 60, 61, 62, 63, 66, 64, 65, 67,
      68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 117, 118, 134, 135, 139,
      166,
  ],
  'osdGroupPIDOutputs': <int>[
      79, 80, 81, 82, 83, 84,
  ],
};
