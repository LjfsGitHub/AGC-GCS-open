class InavMixerImageMapEntry {
  final String image;
  final String?
      platform; // matches INAV Configurator PLATFORM keys (MULTIROTOR/AIRPLANE/TRICOPTER/ROVER/BOAT/HELICOPTER)

  const InavMixerImageMapEntry({required this.image, required this.platform});
}

/// Ported from INAV Configurator `js/model.js` mixerList (id -> image/platform).
class InavMixerImageMap {
  static const Map<int, InavMixerImageMapEntry> byPresetId = {
    1: InavMixerImageMapEntry(image: 'tri', platform: 'TRICOPTER'),
    2: InavMixerImageMapEntry(image: 'quad_p', platform: 'MULTIROTOR'),
    3: InavMixerImageMapEntry(image: 'quad_x', platform: 'MULTIROTOR'),
    4: InavMixerImageMapEntry(image: 'bicopter', platform: 'MULTIROTOR'),
    6: InavMixerImageMapEntry(image: 'y6', platform: 'MULTIROTOR'),
    7: InavMixerImageMapEntry(image: 'hex_p', platform: 'MULTIROTOR'),
    8: InavMixerImageMapEntry(image: 'flying_wing', platform: 'AIRPLANE'),
    9: InavMixerImageMapEntry(image: 'y4', platform: 'MULTIROTOR'),
    10: InavMixerImageMapEntry(image: 'hex_x', platform: 'MULTIROTOR'),
    11: InavMixerImageMapEntry(image: 'octo_x8', platform: 'MULTIROTOR'),
    12: InavMixerImageMapEntry(image: 'octo_flat_p', platform: 'MULTIROTOR'),
    13: InavMixerImageMapEntry(image: 'octo_flat_x', platform: 'MULTIROTOR'),
    14: InavMixerImageMapEntry(image: 'airplane', platform: null),
    15: InavMixerImageMapEntry(image: 'custom', platform: 'HELICOPTER'),
    16: InavMixerImageMapEntry(image: 'custom', platform: 'HELICOPTER'),
    17: InavMixerImageMapEntry(image: 'vtail_quad', platform: 'MULTIROTOR'),
    18: InavMixerImageMapEntry(image: 'custom', platform: 'MULTIROTOR'),
    20: InavMixerImageMapEntry(image: 'custom', platform: 'MULTIROTOR'),
    21: InavMixerImageMapEntry(image: 'custom', platform: 'MULTIROTOR'),
    22: InavMixerImageMapEntry(image: 'atail_quad', platform: 'MULTIROTOR'),
    23: InavMixerImageMapEntry(image: 'custom', platform: 'MULTIROTOR'),
    24: InavMixerImageMapEntry(image: 'airplane', platform: null),
    25: InavMixerImageMapEntry(image: 'custom', platform: 'TRICOPTER'),
    26: InavMixerImageMapEntry(image: 'airplane', platform: null),
    27: InavMixerImageMapEntry(image: 'flying_wing', platform: 'AIRPLANE'),
    28: InavMixerImageMapEntry(image: 'airplane_vtail', platform: null),
    29: InavMixerImageMapEntry(image: 'airplane_vtail_single', platform: null),
    30: InavMixerImageMapEntry(image: 'airplane_norudder', platform: null),
    31: InavMixerImageMapEntry(image: 'custom', platform: 'ROVER'),
    32: InavMixerImageMapEntry(image: 'custom', platform: 'BOAT'),
    34: InavMixerImageMapEntry(image: 'airplane_vtail', platform: null),
  };
}
