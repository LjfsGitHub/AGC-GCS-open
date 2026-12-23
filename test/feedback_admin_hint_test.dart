import 'package:flutter_test/flutter_test.dart';

String? duplicateOpenTicketHint(List<Map<String, dynamic>> list) {
  final openByUser = <int, List<DateTime>>{};
  for (final row in list) {
    if (row['status']?.toString() != 'open') continue;
    final uid = row['user_id'];
    if (uid is! int) continue;
    final createdRaw = row['created_at']?.toString();
    if (createdRaw == null || createdRaw.isEmpty) continue;
    final created = DateTime.tryParse(createdRaw);
    if (created == null) continue;
    openByUser.putIfAbsent(uid, () => []).add(created);
  }
  for (final times in openByUser.values) {
    if (times.length < 2) continue;
    times.sort();
    for (var i = 1; i < times.length; i++) {
      if (times[i].difference(times[i - 1]).inMinutes <= 60) {
        return 'merge_hint';
      }
    }
  }
  return null;
}

void main() {
  test('管理端：同用户 1h 内多条 open 触发合并提示逻辑', () {
    final t0 = DateTime.utc(2026, 10, 30, 8, 57);
    expect(
      duplicateOpenTicketHint([
        {
          'status': 'open',
          'user_id': 1309,
          'created_at': t0.toIso8601String(),
        },
        {
          'status': 'open',
          'user_id': 1309,
          'created_at': t0.add(const Duration(minutes: 8)).toIso8601String(),
        },
      ]),
      'merge_hint',
    );
  });
}
