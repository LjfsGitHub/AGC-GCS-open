enum MissionTemplateShape {
  circle,
  hexagon,
  bow,
  star,
}

enum MissionTemplateDirection {
  clockwise,
  counterClockwise,
}

enum MissionTemplateReferencePoint {
  home,
  mapCenter,
  selectedWaypoint,
}

enum CircleStartPoint {
  top,
  right,
  bottom,
  left,
}

enum HexagonOrientation {
  flatTop,
  pointyTop,
}

enum HexagonStartVertex {
  a,
  b,
  c,
  d,
  e,
  f,
}

enum BowStartPoint {
  topLeft,
  topRight,
  bottomLeft,
  bottomRight,
}

class MissionTemplateBasicSettings {
  final double altitudeMeters;
  final double horizontalSpeedMs;
  final double verticalSpeedMs;

  const MissionTemplateBasicSettings({
    required this.altitudeMeters,
    required this.horizontalSpeedMs,
    required this.verticalSpeedMs,
  });

  MissionTemplateBasicSettings copyWith({
    double? altitudeMeters,
    double? horizontalSpeedMs,
    double? verticalSpeedMs,
  }) {
    return MissionTemplateBasicSettings(
      altitudeMeters: altitudeMeters ?? this.altitudeMeters,
      horizontalSpeedMs: horizontalSpeedMs ?? this.horizontalSpeedMs,
      verticalSpeedMs: verticalSpeedMs ?? this.verticalSpeedMs,
    );
  }
}

class MissionTemplateCircleConfig {
  final double diameterMeters;
  final int waypointCount;
  final CircleStartPoint startPoint;

  const MissionTemplateCircleConfig({
    required this.diameterMeters,
    required this.waypointCount,
    required this.startPoint,
  });

  MissionTemplateCircleConfig copyWith({
    double? diameterMeters,
    int? waypointCount,
    CircleStartPoint? startPoint,
  }) {
    return MissionTemplateCircleConfig(
      diameterMeters: diameterMeters ?? this.diameterMeters,
      waypointCount: waypointCount ?? this.waypointCount,
      startPoint: startPoint ?? this.startPoint,
    );
  }
}

class MissionTemplateHexagonConfig {
  final double sideLengthMeters;
  final HexagonOrientation orientation;
  final HexagonStartVertex startVertex;

  const MissionTemplateHexagonConfig({
    required this.sideLengthMeters,
    required this.orientation,
    required this.startVertex,
  });

  MissionTemplateHexagonConfig copyWith({
    double? sideLengthMeters,
    HexagonOrientation? orientation,
    HexagonStartVertex? startVertex,
  }) {
    return MissionTemplateHexagonConfig(
      sideLengthMeters: sideLengthMeters ?? this.sideLengthMeters,
      orientation: orientation ?? this.orientation,
      startVertex: startVertex ?? this.startVertex,
    );
  }
}

class MissionTemplateBowConfig {
  final double lengthMeters;
  final double widthMeters;
  final int waypointCount;
  final BowStartPoint startPoint;

  const MissionTemplateBowConfig({
    required this.lengthMeters,
    required this.widthMeters,
    required this.waypointCount,
    required this.startPoint,
  });

  MissionTemplateBowConfig copyWith({
    double? lengthMeters,
    double? widthMeters,
    int? waypointCount,
    BowStartPoint? startPoint,
  }) {
    return MissionTemplateBowConfig(
      lengthMeters: lengthMeters ?? this.lengthMeters,
      widthMeters: widthMeters ?? this.widthMeters,
      waypointCount: waypointCount ?? this.waypointCount,
      startPoint: startPoint ?? this.startPoint,
    );
  }
}

class MissionTemplateStarConfig {
  final double sideLengthMeters;

  const MissionTemplateStarConfig({
    required this.sideLengthMeters,
  });

  MissionTemplateStarConfig copyWith({
    double? sideLengthMeters,
  }) {
    return MissionTemplateStarConfig(
      sideLengthMeters: sideLengthMeters ?? this.sideLengthMeters,
    );
  }
}
