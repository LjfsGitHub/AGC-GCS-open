/// Mixer preset id -> 3D model name mapping for INAV Setup page.
///
/// Source: INAV Configurator `js/model.js` (mixerList[].id + mixerList[].model).
class InavMixerPresetModels {
  static const Map<int, String> _idToModelName = <int, String>{
    1: 'tricopter',
    2: 'quad_x',
    3: 'quad_x',
    4: 'custom',
    6: 'y6',
    7: 'hex_plus',
    8: 'flying_wing',
    9: 'y4',
    10: 'hex_x',
    11: 'custom',
    12: 'custom',
    13: 'custom',
    14: 'twin_plane',
    15: 'custom',
    16: 'custom',
    17: 'quad_vtail',
    18: 'custom',
    20: 'custom',
    21: 'custom',
    22: 'quad_atail',
    23: 'custom',
    24: 'twin_plane',
    25: 'custom',
    26: 'twin_plane',
    27: 'flying_wing',
    28: 'vtail_plane',
    29: 'vtail_single_servo_plane',
    30: 'rudderless_plane',
    31: 'custom',
    32: 'custom',
    34: 'vtail_plane',
  };

  /// Returns a model name like `quad_x`, `flying_wing`, etc.
  ///
  /// Unknown or `custom` presets fall back to `fallback`.
  static String modelNameForPreset(int presetId) {
    final name = _idToModelName[presetId];
    if (name == null || name.isEmpty) return 'fallback';
    if (name == 'custom') return 'fallback';
    return name;
  }
}
