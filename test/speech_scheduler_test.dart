import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/tts/speech_scheduler.dart';

void main() {
  group('SpeechScheduler - 事件必报，不被状态播报挤掉', () {
    test('event 入队后排在已排队的 status 之前', () {
      final s = SpeechScheduler();
      final status = SpeechRequest(text: '遥测', kind: SpeechKind.status);
      final event = SpeechRequest(text: '已解锁', kind: SpeechKind.event);

      s.enqueue('status:telemetry', status);
      s.enqueue('event:已解锁', event);

      expect(s.head, same(event), reason: '告警事件应插到遥测之前');
      s.take();
      expect(s.head, same(status));
    });

    test('正在播的那条不被打断（take 之后才出队）', () {
      final s = SpeechScheduler();
      final playing = SpeechRequest(text: '手动模式', kind: SpeechKind.event);
      final status = SpeechRequest(text: '遥测', kind: SpeechKind.status);

      s.enqueue('event:手动模式', playing);
      final taken = s.take(); // 模拟 worker 取走正在播
      expect(taken, same(playing));
      expect(s.length, 0);

      // 播报中又来了遥测 + 新告警：排队，不打断正在播的
      s.enqueue('status:telemetry', status);
      expect(s.head, same(status));
    });

    test('多条 event 之间保持 FIFO', () {
      final s = SpeechScheduler();
      final a = SpeechRequest(text: '已解锁', kind: SpeechKind.event);
      final b = SpeechRequest(text: '手动模式', kind: SpeechKind.event);

      s.enqueue('event:已解锁', a);
      s.enqueue('event:手动模式', b);

      expect(s.take(), same(a));
      expect(s.take(), same(b));
    });
  });

  group('SpeechScheduler - 同类只留最新，避免堆积', () {
    test('同 key status 被新值替换，旧请求 done 收口', () async {
      final s = SpeechScheduler();
      final oldReq = SpeechRequest(text: '高度10米', kind: SpeechKind.status);
      final newReq = SpeechRequest(text: '高度20米', kind: SpeechKind.status);

      s.enqueue('status:telemetry', oldReq);
      s.enqueue('status:telemetry', newReq);

      expect(s.length, 1);
      expect(s.head, same(newReq));
      expect(oldReq.done.isCompleted, isTrue, reason: '旧请求必须收口，防止 await 挂死');
      expect(newReq.done.isCompleted, isFalse);
    });

    test('同 key event 被新值替换，旧请求 done 收口', () async {
      final s = SpeechScheduler();
      final oldReq = SpeechRequest(text: '速度低', kind: SpeechKind.event);
      final newReq = SpeechRequest(text: '速度高', kind: SpeechKind.event);

      s.enqueue('event:注意速度', oldReq);
      s.enqueue('event:注意速度', newReq);

      expect(s.length, 1);
      expect(s.head, same(newReq));
      expect(oldReq.done.isCompleted, isTrue);
    });

    test('take 后同 key 可再次入队（不误判为重复）', () {
      final s = SpeechScheduler();
      final first = SpeechRequest(text: '注意电压', kind: SpeechKind.event);
      final second = SpeechRequest(text: '注意电压', kind: SpeechKind.event);

      s.enqueue('event:注意电压', first);
      s.take();
      s.enqueue('event:注意电压', second);

      expect(s.head, same(second));
      expect(s.length, 1);
    });
  });

  group('SpeechScheduler - 有界容量，突发不无限堆积', () {
    test('超容量时优先淘汰最旧的 status', () {
      final s = SpeechScheduler(capacity: 3);
      final stuckEvent = SpeechRequest(text: '告警', kind: SpeechKind.event);
      final statuses = <SpeechRequest>[];

      s.enqueue('event:a', stuckEvent);
      for (var i = 0; i < 6; i++) {
        final r = SpeechRequest(text: '遥测$i', kind: SpeechKind.status);
        statuses.add(r);
        s.enqueue('status:$i', r);
      }

      expect(s.length, 3);
      expect(s.head, same(stuckEvent), reason: 'event 不应被 status 挤掉');
      expect(statuses[0].done.isCompleted, isTrue, reason: '被淘汰的旧 status 要收口');
    });

    test('全是 event 时超容量淘汰最旧的 event', () {
      final s = SpeechScheduler(capacity: 2);
      final a = SpeechRequest(text: 'A', kind: SpeechKind.event);
      final b = SpeechRequest(text: 'B', kind: SpeechKind.event);
      final c = SpeechRequest(text: 'C', kind: SpeechKind.event);

      s.enqueue('event:a', a);
      s.enqueue('event:b', b);
      s.enqueue('event:c', c);

      expect(s.length, 2);
      expect(a.done.isCompleted, isTrue);
      expect(s.take(), same(b));
      expect(s.take(), same(c));
    });
  });

  group('SpeechScheduler - complete/clear 收口等待者', () {
    test('complete 让队首 done 完成', () async {
      final s = SpeechScheduler();
      final r = SpeechRequest(text: '已解锁', kind: SpeechKind.event);
      s.enqueue('event:已解锁', r);
      final taken = s.take();
      SpeechScheduler.finish(taken!);
      expect(r.done.isCompleted, isTrue);
    });

    test('clear 收口所有等待者并清空队列', () {
      final s = SpeechScheduler();
      final a = SpeechRequest(text: 'A', kind: SpeechKind.event);
      final b = SpeechRequest(text: 'B', kind: SpeechKind.status);
      s.enqueue('event:a', a);
      s.enqueue('status:b', b);

      s.clear();

      expect(s.isEmpty, isTrue);
      expect(a.done.isCompleted, isTrue);
      expect(b.done.isCompleted, isTrue);
    });
  });
}
