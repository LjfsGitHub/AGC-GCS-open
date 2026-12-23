import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/param_config_upload_service.dart';
import 'package:agc_flutter/utils/app_text.dart';
import 'package:agc_flutter/utils/vehicle_type_detector.dart';

void main() {
  // AppText.syncLocale(null) 不会清除已设置的 locale（实现里忽略 null），
  // 所以每个用例前显式设成简体作为基准，避免用例之间互相污染。
  setUp(() => AppText.syncLocale(const Locale('zh', 'CN')));
  tearDown(() => AppText.syncLocale(const Locale('zh', 'CN')));

  test('encodeRelativePath encodes each segment', () {
    expect(
      ParamConfigUploadService.encodeRelativePath('AET/Config/固定翼/单发平尾'),
      'AET/Config/%E5%9B%BA%E5%AE%9A%E7%BF%BC/%E5%8D%95%E5%8F%91%E5%B9%B3%E5%B0%BE',
    );
  });

  group('服务器目录名不随界面语言变化', () {
    // 用户 2026-11-15 反馈：英文界面的客户上传/读取配置失败。
    // 根因是路径里用了 AppText.ui('固定翼')，英文下变成 Fixed-wing。
    for (final locale in <Locale>[
      const Locale('zh', 'CN'),
      const Locale('zh', 'TW'),
      const Locale('en'),
    ]) {
      test('locale=$locale 路径仍是中文内部键', () {
        AppText.syncLocale(locale);
        final service = ParamConfigUploadService();

        expect(service.getUploadPath(VehicleType.plane, null),
            'AET/Config/固定翼/通用');
        expect(service.getUploadPath(VehicleType.copter, null),
            'AET/Config/多旋翼/通用');
        expect(service.getCategoryPath(VehicleType.plane),
            'AET/Config/固定翼');
        expect(service.getRoverBoatDownloadCategoryPath(),
            'AET/Config/地面车辆');
        expect(
          service.getUploadPathWithSubDir(VehicleType.plane, '单发平尾'),
          'AET/Config/固定翼/单发平尾',
        );
      });
    }

    test('机型子目录列表返回服务器中文目录名', () {
      AppText.syncLocale(const Locale('en'));
      final service = ParamConfigUploadService();
      final dirs = service.getSubDirsForCategory(VehicleType.plane);
      expect(dirs, contains('单发平尾'));
      expect(dirs, contains('4+2倾转'));
      expect(dirs.any((d) => d == 'Fixed-wing' || d == 'Multirotor'), isFalse);
    });
  });

  group('mapWithConcurrency', () {
    test('单项抛异常不影响其它项（部分成功保留）', () async {
      final results = await mapWithConcurrency<int, int>(
        [1, 2, 3, 4, 5],
        (n) async {
          if (n == 3) throw StateError('boom');
          await Future<void>.delayed(const Duration(milliseconds: 1));
          return n * 10;
        },
        concurrency: 3,
      );
      expect(results.toSet(), {10, 20, 40, 50});
    });

    test('返回 null 的项被跳过', () async {
      final results = await mapWithConcurrency<int, int>(
        [1, 2, 3],
        (n) async => n == 2 ? null : n,
        concurrency: 2,
      );
      expect(results.toSet(), {1, 3});
    });

    test('并发数不超过上限', () async {
      var active = 0;
      var peak = 0;
      await mapWithConcurrency<int, int>(
        List.generate(20, (i) => i),
        (n) async {
          active++;
          if (active > peak) peak = active;
          await Future<void>.delayed(const Duration(milliseconds: 2));
          active--;
          return n;
        },
        concurrency: 4,
      );
      expect(peak, lessThanOrEqualTo(4));
    });

    test('空列表直接返回，不启动 worker', () async {
      var called = false;
      final results = await mapWithConcurrency<int, int>(
        <int>[],
        (n) async {
          called = true;
          return n;
        },
      );
      expect(results, isEmpty);
      expect(called, isFalse);
    });

    test('所有任务都被取到，不会漏项或重复', () async {
      final results = await mapWithConcurrency<int, int>(
        List.generate(50, (i) => i),
        (n) async => n,
        concurrency: 6,
      );
      expect(results.length, 50);
      expect(results.toSet().length, 50);
    });
  });

  test('ParamConfigListException 保留状态码与可读文案', () {
    final e = ParamConfigListException(
      statusCode: 401,
      message: '请先登录 AGC 客户端后再下载配置文件',
    );
    expect(e.statusCode, 401);
    expect(e.toString(), contains('请先登录'));
  });

  group('配置分享讨论串 key（论坛点赞定位用）', () {
    // 用户 2026-12-06 反馈：配置分享的卡片/详情点赞点了没反应，帖子正常。
    // 根因是讨论串只在有人评论后才创建，前端拿不到 thread_id 就静默 return。
    // 修复后点赞靠 configKey 兜底建串，所以 key 必须与后端
    // normalizeConfigKey 完全一致（反斜杠转 /、去末尾斜杠、baseName 不带扩展名）。
    ParamConfigInfo info(String fullPath, String baseName) => ParamConfigInfo(
          baseName: baseName,
          subDir: '单发平尾',
          fullPath: fullPath,
          meta: const {},
        );

    test('正斜杠路径原样拼接', () {
      expect(
        info('AET/Config/固定翼/单发平尾', 'Y3垂起').configKey,
        'AET/Config/固定翼/单发平尾/Y3垂起',
      );
    });

    test('反斜杠路径归一化为正斜杠', () {
      expect(
        info(r'AET\Config\固定翼\单发平尾', 'Y3垂起').configKey,
        'AET/Config/固定翼/单发平尾/Y3垂起',
      );
    });

    test('末尾斜杠被去掉，不会出现双斜杠', () {
      expect(
        info('AET/Config/固定翼/单发平尾/', 'Y3垂起').configKey,
        'AET/Config/固定翼/单发平尾/Y3垂起',
      );
      expect(
        info(r'AET\Config\固定翼\单发平尾\', 'Y3垂起').configKey,
        'AET/Config/固定翼/单发平尾/Y3垂起',
      );
    });
  });
}
