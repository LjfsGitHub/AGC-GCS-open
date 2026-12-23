import 'package:agc_flutter/models/inav/inav_logic_condition_meta.dart';
import 'package:flutter_test/flutter_test.dart';

/// 编程页逻辑条件元数据的完整性回归。
///
/// 这张表是从官方 `js/logicConditionOperators.js` +
/// `js/logicConditionOperantTypes.js` 机械生成的。数量对不上就说明
/// 换了官方版本后忘了重新生成 —— 那时下拉里会缺项，用户配不出条件。
void main() {
  test('操作符 57 个，id 连续且唯一', () {
    expect(inavLogicOperators.length, 57);
    final ids = inavLogicOperators.map((e) => e.id).toSet();
    expect(ids.length, 57);
    expect(ids.reduce((a, b) => a < b ? a : b), 0);
    expect(ids.reduce((a, b) => a > b ? a : b), 56);
  });

  test('操作符分组齐全（7 组）', () {
    final groups = inavLogicOperators.map((e) => e.group).toSet();
    expect(groups.length, 7);
    for (final g in [
      'Active',
      'Comparison',
      'RC Switch Check',
      'Logic Switches',
      'Maths',
      'Variables',
      'Set Flight Parameter',
    ]) {
      expect(groups, contains(g));
    }
  });

  test('抽样核对官方定义', () {
    final equal = inavLogicOperatorById(1)!;
    expect(equal.name, 'Equal (A = B)');
    expect(equal.hasOperandA, isTrue);
    expect(equal.hasOperandB, isTrue);
    expect(equal.isBoolean, isTrue);

    // 0 = True，没有操作数
    final t = inavLogicOperatorById(0)!;
    expect(t.name, 'True');
    expect(t.hasOperandA, isFalse);
    expect(t.hasOperandB, isFalse);

    expect(inavLogicOperatorById(999), isNull);
  });

  test('操作数类型 8 种，字典内容完整', () {
    expect(inavOperandTypes.length, 8);
    expect(inavOperandTypes[0]!.isPlainValue, isTrue);
    expect(inavOperandTypes[0]!.min, -1000000);
    expect(inavOperandTypes[0]!.max, 1000000);

    final rc = inavOperandTypes[1]!;
    expect(rc.isRange, isTrue);
    expect(rc.min, 1);
    expect(rc.max, 34);

    final flight = inavOperandTypes[2]!;
    expect(flight.isDictionary, isTrue);
    expect(flight.values.length, 50);
    expect(flight.values[0], startsWith('ARM timer'));
    expect(flight.values[17], 'Is Armed');

    expect(inavOperandTypes[3]!.values.length, 17);
    expect(inavOperandTypes[7]!.values.length, 14);
    expect(inavOperandTypes[7]!.values[1], 'Current Waypoint Index');
  });

  test('每种输出类型都存在（39 布尔 / 14 数值 / 4 无输出）', () {
    final counts = <InavLogicOutput, int>{};
    for (final op in inavLogicOperators) {
      counts[op.output] = (counts[op.output] ?? 0) + 1;
    }
    expect(counts[InavLogicOutput.boolean], 39);
    expect(counts[InavLogicOutput.raw], 14);
    expect(counts[InavLogicOutput.none], 4);
  });
}
