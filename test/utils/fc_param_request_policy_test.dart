import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/utils/fc_param_request_policy.dart';

void main() {
  group('fcParamCacheIsComplete', () {
    test('USB 全量拉参完成：1097/1097 判定完整', () {
      expect(
        fcParamCacheIsComplete(cachedCount: 1097, declaredCount: 1097),
        isTrue,
      );
    });

    test('接近完成（差 1 个）仍算完整，容差内不触发全量重拉', () {
      expect(
        fcParamCacheIsComplete(cachedCount: 1096, declaredCount: 1097),
        isTrue,
      );
    });

    test('只拉到一部分（368/1097）不算完整，保留全量重拉行为', () {
      expect(
        fcParamCacheIsComplete(cachedCount: 368, declaredCount: 1097),
        isFalse,
      );
      expect(
        fcParamCacheIsComplete(cachedCount: 700, declaredCount: 1097),
        isFalse,
      );
    });

    test('飞控未声明总数时用保守下限判定', () {
      expect(
        fcParamCacheIsComplete(cachedCount: 1097, declaredCount: 0),
        isTrue,
      );
      expect(
        fcParamCacheIsComplete(cachedCount: 199, declaredCount: 0),
        isFalse,
      );
    });

    test('异常总数（uint16 溢出等）也退回保守下限', () {
      expect(
        fcParamCacheIsComplete(cachedCount: 300, declaredCount: 65535),
        isTrue,
      );
      expect(
        fcParamCacheIsComplete(cachedCount: 8, declaredCount: 65535),
        isFalse,
      );
    });

    test('空缓存一律不算完整', () {
      expect(
        fcParamCacheIsComplete(cachedCount: 0, declaredCount: 1097),
        isFalse,
      );
      expect(
        fcParamCacheIsComplete(cachedCount: 0, declaredCount: 0),
        isFalse,
      );
    });

    test('小参数表按声明总数比例判定，不受 200 下限影响', () {
      expect(
        fcParamCacheIsComplete(cachedCount: 119, declaredCount: 120),
        isTrue,
      );
      expect(
        fcParamCacheIsComplete(cachedCount: 100, declaredCount: 120),
        isFalse,
      );
    });

    test('可注入阈值，便于不同固件口径复用', () {
      expect(
        fcParamCacheIsComplete(
          cachedCount: 45,
          declaredCount: 50,
          minCachedCount: 30,
          completenessRatio: 0.9,
        ),
        isTrue,
      );
      expect(
        fcParamCacheIsComplete(
          cachedCount: 44,
          declaredCount: 50,
          minCachedCount: 30,
          completenessRatio: 0.9,
        ),
        isFalse,
      );
    });
  });
}
