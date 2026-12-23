import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/utils/zh_hant_table.dart';

/// 回归：繁体界面下，页面里 `_t(zh: ..., en: ...)` 的简体文案要按字形与
/// 台湾用语转成繁体，而不是原样显示简体。
void main() {
  test('常用词按台湾用语转换', () {
    expect(toTraditionalChinese('设置'), '設定');
    expect(toTraditionalChinese('默认值'), '預設值');
    expect(toTraditionalChinese('数据链路'), '資料鏈路');
    expect(toTraditionalChinese('加载并保存文件'), '載入並儲存檔案');
  });

  test('整句按字形转换', () {
    expect(
      toTraditionalChinese('参数说明：电机转速控制器增益，用于补偿短期变化。'),
      '參數說明：電機轉速控制器增益，用於補償短期變化。',
    );
  });

  test('ASCII、数字与占位符原样保留', () {
    expect(toTraditionalChinese('GPS_TYPE = 0 (0b0)'), 'GPS_TYPE = 0 (0b0)');
    expect(toTraditionalChinese('剩余 {count} 次'), '剩餘 {count} 次');
    expect(toTraditionalChinese(''), '');
  });

  test('已经是繁体时不会被二次转换', () {
    const text = '參數說明：馬達轉速';
    expect(toTraditionalChinese(text), text);
  });
}
