/// 参数分类/排序 isolate 辅助（备份版大类规则）。
int agcNaturalCompare(String a, String b) {
  int indexA = 0;
  int indexB = 0;

  while (true) {
    if (indexA >= a.length) {
      return indexB >= b.length ? 0 : -1;
    }
    if (indexB >= b.length) {
      return 1;
    }

    final charA = a[indexA];
    final charB = b[indexB];
    final codeA = charA.codeUnitAt(0);
    final codeB = charB.codeUnitAt(0);

    if (codeA >= 48 && codeA <= 57 && codeB >= 48 && codeB <= 57) {
      int startA = indexA;
      int startB = indexB;

      while (indexA < a.length && a[indexA] == '0') {
        indexA++;
      }
      while (indexB < b.length && b[indexB] == '0') {
        indexB++;
      }

      int endA = indexA;
      int endB = indexB;
      while (endA < a.length) {
        final code = a[endA].codeUnitAt(0);
        if (code >= 48 && code <= 57) {
          endA++;
        } else {
          break;
        }
      }
      while (endB < b.length) {
        final code = b[endB].codeUnitAt(0);
        if (code >= 48 && code <= 57) {
          endB++;
        } else {
          break;
        }
      }

      final numStrA = a.substring(startA, endA);
      final numStrB = b.substring(startB, endB);

      if (numStrA.isEmpty && numStrB.isEmpty) {
        indexA = endA;
        indexB = endB;
        continue;
      }
      if (numStrA.isEmpty) return -1;
      if (numStrB.isEmpty) return 1;

      final numA = int.tryParse(numStrA) ?? 0;
      final numB = int.tryParse(numStrB) ?? 0;
      if (numA != numB) {
        return numA.compareTo(numB);
      }

      indexA = endA;
      indexB = endB;
      continue;
    }

    if (codeA != codeB) {
      return codeA.compareTo(codeB);
    }
    indexA++;
    indexB++;
  }
}

const List<Map<String, dynamic>> _agcBackupCategoryRules = [
  {'name': 'VTOL', 'prefixes': ['Q']},
  {'name': 'CAN Settings', 'prefixes': ['CAN']},
  {'name': 'GPS Settings', 'prefixes': ['GPS']},
  {'name': 'IMU Settings', 'prefixes': ['INS', 'IMU']},
  {'name': 'OSD', 'prefixes': ['OSD']},
  {'name': 'Serial Settings', 'prefixes': ['SERIAL']},
  {
    'name': 'RC Settings',
    'prefixes': [
      'RC16',
      'RC15',
      'RC14',
      'RC13',
      'RC12',
      'RC11',
      'RC10',
      'RC9',
      'RC8',
      'RC7',
      'RC6',
      'RC5',
      'RC4',
      'RC3',
      'RC2',
      'RC1',
      'RC',
    ],
  },
  {'name': 'Battery Settings', 'prefixes': ['BATT', 'BAT']},
  {'name': 'Compass', 'prefixes': ['COMPASS']},
  {'name': 'Flight Modes', 'prefixes': ['FLIGHT_MODE', 'MODE']},
  {'name': 'Waypoint Navigation', 'prefixes': ['WPNAV', 'WP']},
  {'name': 'RTL Settings', 'prefixes': ['SMART_RTL', 'RTL']},
  {'name': 'Landing Settings', 'prefixes': ['PRECLAND', 'LAND']},
  {'name': 'Arming Settings', 'prefixes': ['ARMING', 'ARM']},
  {'name': 'Accelerometer', 'prefixes': ['ACC']},
  {'name': 'Gyroscope', 'prefixes': ['GYR']},
  {'name': 'Magnetometer', 'prefixes': ['MAG']},
  {'name': 'Barometer', 'prefixes': ['BARO']},
  {'name': 'Airspeed', 'prefixes': ['AIRSPEED', 'ARSPD', 'ARSP']},
  {'name': 'Altitude', 'prefixes': ['ALT']},
  {'name': 'Speed', 'prefixes': ['SPEED']},
  {'name': 'Attitude', 'prefixes': ['AHRS', 'ATT']},
  {'name': 'Servo', 'prefixes': ['SERVO']},
  {'name': 'Motor', 'prefixes': ['MOTOR', 'MOT']},
  {'name': 'ESC', 'prefixes': ['ESC']},
  {'name': 'Failsafe', 'prefixes': ['FS_', 'FS']},
];

/// isolate 入参/出参：分类名 -> [[name, value], ...]
Map<String, List<List<Object>>> agcCategorizeParametersIsolate(
    Map<String, double> parameters) {
  final categories = <String, List<List<Object>>>{};

  for (final entry in parameters.entries) {
    final name = entry.key;
    final value = entry.value;
    final upper = name.toUpperCase();

    String category = 'Other';
    if (upper.startsWith('OSD')) {
      category = 'OSD';
    } else {
      for (final rule in _agcBackupCategoryRules) {
        final prefixes = rule['prefixes']! as List<dynamic>;
        for (final prefix in prefixes) {
          if (upper.startsWith(prefix as String)) {
            category = rule['name']! as String;
            break;
          }
        }
        if (category != 'Other') break;
      }
    }

    (categories[category] ??= []).add([name, value]);
  }

  for (final key in categories.keys) {
    categories[key]!.sort(
        (a, b) => agcNaturalCompare(a[0] as String, b[0] as String));
  }

  return categories;
}

/// isolate：全量参数按名自然排序。
List<List<Object>> agcSortAllParametersIsolate(Map<String, double> parameters) {
  final list = parameters.entries
      .map((e) => <Object>[e.key, e.value])
      .toList(growable: false);
  list.sort((a, b) => agcNaturalCompare(a[0] as String, b[0] as String));
  return list;
}

/// isolate：解析 .param 文件文本。
Map<String, double> agcParseParamFileIsolate(String fileContent) {
  final params = <String, double>{};
  for (final line in fileContent.split('\n')) {
    final trimmedLine = line.trim();
    if (trimmedLine.isEmpty || trimmedLine.startsWith('#')) {
      continue;
    }

    String? paramName;
    double? paramValue;

    if (trimmedLine.contains(',')) {
      final parts = trimmedLine.split(',');
      if (parts.length >= 2) {
        paramName = parts[0].trim();
        paramValue = double.tryParse(parts[1].trim());
      }
    } else {
      final parts = trimmedLine.split(RegExp(r'\s+'));
      if (parts.length >= 2) {
        paramName = parts[0].trim();
        paramValue = double.tryParse(parts[1].trim());
      }
    }

    if (paramName != null && paramName.isNotEmpty && paramValue != null) {
      params[paramName] = paramValue;
    }
  }
  return params;
}

Map<String, List<MapEntry<String, double>>> agcConvertCategorizedRaw(
    Map<String, List<List<Object>>> raw) {
  return raw.map(
    (category, entries) => MapEntry(
      category,
      entries
          .map((e) => MapEntry(e[0] as String, e[1] as double))
          .toList(growable: false),
    ),
  );
}

List<MapEntry<String, double>> agcConvertSortedRaw(List<List<Object>> raw) {
  return raw
      .map((e) => MapEntry(e[0] as String, e[1] as double))
      .toList(growable: false);
}
