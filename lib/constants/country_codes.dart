import '../utils/app_text.dart';
/// 国家/地区码：用于登录、注册、验证码等手机号前的下拉选择（国旗 + 区号）
class CountryCode {
  const CountryCode({
    required this.flag,
    required this.code,
    required this.name,
  });

  /// 国旗 Unicode 字符（如 🇨🇳）
  final String flag;

  /// 区号数字字符串（如 "86"），不含 +
  final String code;

  /// 显示名称（如 "中国"）
  final String name;

  /// 带 + 的区号，如 "+86"
  String get dial => '+$code';

  @override
  String toString() => '$flag $dial';
}

/// 常用国家/地区码列表（中国置顶）
List<CountryCode> kCountryCodes = [
  CountryCode(flag: '🇨🇳', code: '86', name: AppText.ui('中国')),
  CountryCode(flag: '🇺🇸', code: '1', name: AppText.ui('美国')),
  CountryCode(flag: '🇬🇧', code: '44', name: AppText.ui('英国')),
  CountryCode(flag: '🇯🇵', code: '81', name: AppText.ui('日本')),
  CountryCode(flag: '🇰🇷', code: '82', name: AppText.ui('韩国')),
  CountryCode(flag: '🇭🇰', code: '852', name: AppText.ui('香港')),
  CountryCode(flag: '🇲🇴', code: '853', name: AppText.ui('澳门')),
  CountryCode(flag: '🇹🇼', code: '886', name: AppText.ui('台湾')),
  CountryCode(flag: '🇸🇬', code: '65', name: AppText.ui('新加坡')),
  CountryCode(flag: '🇲🇾', code: '60', name: AppText.ui('马来西亚')),
  CountryCode(flag: '🇩🇪', code: '49', name: AppText.ui('德国')),
  CountryCode(flag: '🇫🇷', code: '33', name: AppText.ui('法国')),
  CountryCode(flag: '🇷🇺', code: '7', name: AppText.ui('俄罗斯')),
  CountryCode(flag: '🇮🇳', code: '91', name: AppText.ui('印度')),
  CountryCode(flag: '🇦🇺', code: '61', name: AppText.ui('澳大利亚')),
  CountryCode(flag: '🇨🇦', code: '1', name: AppText.ui('加拿大')),
  CountryCode(flag: '🇧🇷', code: '55', name: AppText.ui('巴西')),
];

/// 默认选中的国家码（中国）
CountryCode get kDefaultCountryCode => kCountryCodes.first;
