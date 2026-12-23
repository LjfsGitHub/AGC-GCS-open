import 'dart:math' show max, min;

import 'package:pinyin/pinyin.dart';

/// 语音识别结果后处理：去噪、常见错字纠正、中文数字短语展开。
class VoiceTextNormalizer {
  VoiceTextNormalizer._();

  /// STT 同音/近音误识 → 指令常用词（键长降序，避免子串抢先替换）。
  static final List<MapEntry<String, String>> _orderedSttLexiconFixes =
      _buildOrderedSttLexiconFixes();

  static List<MapEntry<String, String>> _buildOrderedSttLexiconFixes() {
    final m = <String, String>{
      // —— 长词优先：智能返航、飞行模式等 ——
      '只能返航': '智能返航',
      '智能反航': '智能返航',
      '职能返航': '智能返航',
      '志能返航': '智能返航',
      '非行模式': '飞行模式',
      '飞型模式': '飞行模式',
      '灰行模式': '飞行模式',
      '当前莫式': '当前模式',
      '什么莫式': '什么模式',
      '殿池还有多少电': '电池还有多少电',
      '殿量多少': '电量多少',
      '电亮多少': '电量多少',
      '切花到': '切换到',
      '切还到': '切换到',
      '且换到': '切换到',
      '设为丁高': '设为定高',
      '进入子稳': '进入自稳',
      '进入智稳': '进入自稳',
      // —— 飞行模式 / 核心词（与 [VoiceFlightModeLexicon] 对齐）——
      '自刎': '自稳',
      '自吻': '自稳',
      '自文': '自稳',
      '紫文': '自稳',
      '子文': '自稳',
      '资稳': '自稳',
      '紫稳': '自稳',
      '智文': '自稳',
      '至稳': '自稳',
      '之稳': '自稳',
      '自问': '自稳',
      '自紊': '自稳',
      '自温': '自稳',
      '字紊': '自稳',
      '子紊': '自稳',
      '子温': '自稳',
      '子问': '自稳',
      '四稳': '自稳',
      '死稳': '自稳',
      '丁告': '定高',
      '订告': '定高',
      '定告': '定高',
      '顶告': '定高',
      '引到模式': '引导',
      '樱导': '引导',
      '因到': '引导',
      '引道': '引导',
      '影导': '引导',
      '稳导': '引导',
      '以导': '引导',
      '义导': '引导',
      '字动': '自动',
      '自东': '自动',
      '子动': '自动',
      '紫动': '自动',
      '子洞': '自动',
      '字洞': '自动',
      '紫东': '自动',
      '定点模式': '定点',
      '定店': '定点',
      '丁点': '定点',
      '订点': '定点',
      '碘定': '定点',
      '运洞': '运动',
      '韵动': '运动',
      '云动': '运动',
      '运东': '运动',
      '提技': '特技',
      '体技': '特技',
      '梯技': '特技',
      '特记': '特技',
      '特际': '特技',
      '首动': '手动',
      '收动': '手动',
      '手东': '手动',
      '首洞': '手动',
      '收洞': '手动',
      '循航': '巡航',
      '训航': '巡航',
      '寻航': '巡航',
      '续航模式': '巡航',
      '盘玄': '盘旋',
      '盘选': '盘旋',
      '潘旋': '盘旋',
      '畔旋': '盘旋',
      '盼旋': '盘旋',
      '炫停': '悬停',
      '旋亭': '悬停',
      '宣停': '悬停',
      '玄亭': '悬停',
      '选亭': '悬停',
      '罗全': '绕圈',
      '绕全': '绕圈',
      '绕券': '绕圈',
      '专向': '转向',
      '转项': '转向',
      '转像': '转向',
      '保池': '保持',
      '宝持': '保持',
      '抱持': '保持',
      '楼特': 'loiter',
      '楼特儿': 'loiter',
      '佛布达不勒b': 'fbwb',
      '佛布达不勒a': 'fbwa',
      'fbw a': 'fbwa',
      'fbw b': 'fbwb',
      'FBW A': 'fbwa',
      'FBW B': 'fbwb',
      // —— 返航 / 任务 ——
      '反航点': '返航点',
      '返行点': '返航点',
      '赞停任务': '暂停任务',
      '暂亭任务': '暂停任务',
      '赞停航线': '暂停航线',
      '记续任务': '继续任务',
      '继序任务': '继续任务',
      '继须任务': '继续任务',
      // —— 高度 / 飞移 ——
      '上生': '上升',
      '上声': '上升',
      '下将': '下降',
      '下讲': '下降',
      '爬生': '爬升',
      '爬绳': '爬升',
      '下酱': '下降',
      '上绳': '上升',
      '朝被': '朝北',
      '超北': '朝北',
      '飞钱': '飞前',
      '正钱': '正前',
      '会加': '回家',
      '灰家': '回家',
      '汇家': '回家',
      '站停任务': '暂停任务',
      '暂听任务': '暂停任务',
      '既续飞': '继续飞',
      '记续飞': '继续飞',
      '既续航线': '继续航线',
      '耍新': 'Refresh',
      // —— 问答常用（与 parser 触发词一致）——
      '几克心': '几颗星',
      '几科星': '几颗星',
      '几可星': '几颗星',
      '鸡颗星': '几颗星',
      '搜心': '搜星',
      '艘星': '搜星',
      '卫心': '卫星',
      '卫性': '卫星',
      '模试': '模式',
      '魔式': '模式',
      '飞形': '飞行',
      '行高': '高度',
      '空苏': '空速',
      '地苏': '地速',
      '链露': '链路',
      '练路': '链路',
      '图船': '图传',
      '途传': '图传',
      '土传': '图传',
      '摇控': '遥控',
      '要控': '遥控',
      '信浩': '信号',
      '星号': '信号',
      '海拨': '海拔',
      '还拔': '海拔',
      '解锁了马': '解锁了吗',
      '上锁了马': '上锁了吗',
      '有没有杰索': '有没有解锁',
      '杰索了吗': '解锁了吗',
      '汇报壮态': '汇报状态',
      '飞型壮态': '飞行状态',
      'stabelize': 'stabilize',
      'stabilise': 'stabilize',
      'althold': 'alt_hold',
      'all hold': 'alt_hold',
      'guy did': 'guided',
      // —— 与既有表合并（保留历史词条）——
      '反航': '返航',
      '翻航': '返航',
      '返行': '返航',
      '饭航': '返航',
      '丁高': '定高',
      '顶高': '定高',
      '订高': '定高',
      '定搞': '定高',
      '顶配': '定高',
      '引到': '引导',
      '阴道': '引导',
      '阴导': '引导',
      '智稳': '自稳',
      '子稳': '自稳',
      '玄停': '悬停',
      '选停': '悬停',
      '罗圈': '绕圈',
      '罗旋': '绕圈',
      '几颗心': '几颗星',
      '卫星数': '卫星',
      '模似': '模式',
      '飞型': '飞行',
      '相对高': '相对高度',
      // —— 计划新增说法常见误识 ——
      '一键反航': '一键返航',
      '立即反航': '立即返航',
      '阿二斯': 'RTH',
      '坑停任务': '暂停任务',
      '恢富任务': '恢复任务',
      '恢富航线': '恢复航线',
      '欧比特': 'orbit',
      '转全': '转圈',
      '绕非': '绕飞',
      '漂移模式': '漂移',
      '奥特une': 'autotune',
      '奥特兔': 'autotune',
      '无鸡皮爱斯引导': '无gps引导',
      '垂文': '垂稳',
      'q罗特': 'qloiter',
      '热气刘': '热气流',
      '训练模式': '训练',
    };
    final entries = m.entries.toList()
      ..sort((a, b) => b.key.length.compareTo(a.key.length));
    return entries;
  }

  static String _applySttLexiconFixes(String s) {
    var out = s;
    for (final e in _orderedSttLexiconFixes) {
      if (e.key.isEmpty) continue;
      out = out.replaceAll(e.key, e.value);
    }
    return out;
  }

  static final List<MapEntry<String, String>> _orderedCnNumeralReplacements =
      _buildCnNumeralReplacements();

  static List<MapEntry<String, String>> _buildCnNumeralReplacements() {
    final m = <String, String>{};

    void add(int n, String cn) => m[cn] = '$n';

    for (var i = 1; i <= 99; i++) {
      final cn = _intToCn(i);
      if (cn.isNotEmpty) {
        add(i, '$cn米');
        add(i, '$cn公尺');
      }
    }
    for (var i = 100; i <= 900; i += 100) {
      final cn = _intToCn(i);
      if (cn.isNotEmpty) add(i, '$cn米');
    }
    add(1000, '一千米');
    add(2000, '两千米');
    add(2000, '二千米');

    // 固定说法（含非「数字+米」结构）
    const extra = <String, String>{
      '一百九十五': '195',
      '一百九十': '190',
      '一百八十五': '185',
      '一百八十': '180',
      '一百七十五': '175',
      '一百七十': '170',
      '一百六十五': '165',
      '一百六十': '160',
      '一百五十五': '155',
      '一百五十': '150',
      '一百四十五': '145',
      '一百四十': '140',
      '一百三十五': '135',
      '一百三十': '130',
      '一百二十五': '125',
      '一百二十': '120',
      '一百一十五': '115',
      '一百一十': '110',
      '一百零五': '105',
      '一百': '100',
      '两百': '200',
      '二百': '200',
      '三百': '300',
      '四百': '400',
      '五百': '500',
      '六百': '600',
      '七百': '700',
      '八百': '800',
      '九百': '900',
      '一千': '1000',
      '两千': '2000',
      '二千': '2000',
      '一万': '10000',
      '九十': '90',
      '八十': '80',
      '七十': '70',
      '六十': '60',
      '五十': '50',
      '四十': '40',
      '三十': '30',
      '二十': '20',
      '十九': '19',
      '十八': '18',
      '十七': '17',
      '十六': '16',
      '十五': '15',
      '十四': '14',
      '十三': '13',
      '十二': '12',
      '十一': '11',
    };
    m.addAll(extra);

    final entries = m.entries.toList()
      ..sort((a, b) => b.key.length.compareTo(a.key.length));
    return entries;
  }

  /// 1–999 的口语读法（用于「N米」；不含「米」字）。
  static String _intToCn(int n) {
    if (n <= 0 || n > 999) return '';
    if (n < 10) return _digit(n);
    if (n == 10) return '十';
    if (n < 20) return '十${_digit(n % 10)}';
    if (n < 100) {
      final t = n ~/ 10;
      final u = n % 10;
      return u == 0 ? '${_digit(t)}十' : '${_digit(t)}十${_digit(u)}';
    }
    final h = n ~/ 100;
    final r = n % 100;
    if (r == 0) return '${_digit(h)}百';
    if (r < 10) return '${_digit(h)}百零${_digit(r)}';
    return '${_digit(h)}百${_intToCn(r)}';
  }

  static String _digit(int d) {
    return const ['', '一', '二', '三', '四', '五', '六', '七', '八', '九'][d];
  }

  /// STT 原始串清洗（在唤醒前缀匹配与 [VoiceCommandParser.parse] 之前调用）。
  static String normalizeStt(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return s;

    const fw = '０１２３４５６７８９　';
    const hw = '0123456789 ';
    for (var i = 0; i < fw.length; i++) {
      s = s.replaceAll(fw[i], hw[i]);
    }
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();

    s = s.replaceAll(RegExp(r'^[呃嗯啊呀哦唉诶欸]+'), '');
    s = s.replaceAll(RegExp(r'\s+[呃嗯啊呀哦唉诶欸]+\s+'), ' ');
    s = s.replaceAll(RegExp(r'那个|这个|就是|然后'), '');

    s = _applySttLexiconFixes(s);

    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// 唤醒前缀比对用：去掉空白与常见标点，避免 STT 多逗号/空格导致字面 [String.startsWith] 失败。
  static String compressForWakePrefixMatch(String s) {
    var t = s.trim();
    if (t.isEmpty) return t;
    t = t.replaceAll(
      RegExp(r'''[\s·•，,。．\.!！?？、;；:：（）\(\)\[\]「」"'“”‘’…]+'''),
      '',
    );
    return t;
  }

  /// 在 [normalizeStt] 后的文本上尝试剥离唤醒前缀（宽松匹配）；无法匹配返回 null。
  static String? stripWakePrefixLenient(String textNorm, String prefixRaw) {
    final prefNorm = normalizeStt(prefixRaw.trim());
    if (prefNorm.isEmpty) return textNorm;

    if (textNorm.startsWith(prefNorm)) {
      return textNorm.substring(prefNorm.length).trim();
    }

    final ct = compressForWakePrefixMatch(textNorm);
    final cp = compressForWakePrefixMatch(prefNorm);
    if (cp.isEmpty) return textNorm;
    if (!ct.startsWith(cp)) {
      final phon = _stripWakePrefixByPinyin(textNorm, prefNorm);
      if (phon != null) return phon;
      return null;
    }

    for (var i = 0; i <= textNorm.length; i++) {
      final sub = textNorm.substring(0, i);
      if (compressForWakePrefixMatch(sub) == cp) {
        return textNorm.substring(i).trim();
      }
    }
    return null;
  }

  static bool _hasCjk(String s) {
    for (final r in s.runes) {
      if (r >= 0x4e00 && r <= 0x9fff) return true;
    }
    return false;
  }

  /// 带声调数字的连续拼音串，用于比对（小写、去空白）。
  static String? _pinyinKeyWithTone(String s) {
    if (s.isEmpty) return '';
    try {
      final raw = PinyinHelper.getPinyin(
        s,
        separator: '',
        format: PinyinFormat.WITH_TONE_NUMBER,
      );
      return raw.toLowerCase().replaceAll(RegExp(r'\s+'), '');
    } catch (_) {
      return null;
    }
  }

  static int _levenshteinAscii(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    final la = a.length;
    final lb = b.length;
    final d = List.generate(
      la + 1,
      (i) => List<int>.filled(lb + 1, 0),
    );
    for (var i = 0; i <= la; i++) {
      d[i][0] = i;
    }
    for (var j = 0; j <= lb; j++) {
      d[0][j] = j;
    }
    for (var i = 1; i <= la; i++) {
      for (var j = 1; j <= lb; j++) {
        final c = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        d[i][j] = min(
          d[i - 1][j] + 1,
          min(d[i][j - 1] + 1, d[i - 1][j - 1] + c),
        );
      }
    }
    return d[la][lb];
  }

  /// 按拼音（含声调）对齐唤醒前缀长度，允许少量编辑距离以覆盖近音/错字。
  static String? _stripWakePrefixByPinyin(String textNorm, String prefNorm) {
    if (!_hasCjk(prefNorm)) return null;
    final prefKey = _pinyinKeyWithTone(prefNorm);
    if (prefKey == null || prefKey.isEmpty) return null;

    final tr = textNorm.runes.toList();
    final pc = prefNorm.runes.length;
    if (tr.isEmpty) return null;

    final lo = max(1, pc - 2);
    final hi = min(tr.length, pc + 2);
    final maxDist = pc <= 1 ? 0 : (pc <= 2 ? 1 : (pc <= 4 ? 2 : 3));

    for (var len = lo; len <= hi; len++) {
      final head = String.fromCharCodes(tr.sublist(0, len));
      if (!_hasCjk(head)) continue;
      final headKey = _pinyinKeyWithTone(head);
      if (headKey == null || headKey.isEmpty) continue;
      if (_levenshteinAscii(headKey, prefKey) <= maxDist) {
        return String.fromCharCodes(tr.sublist(len)).trim();
      }
    }
    return null;
  }

  /// 将「三十五米」「一百五十」等换成阿拉伯数字，便于正则提取。
  static String expandChineseNumerals(String s) {
    var out = s;
    for (final e in _orderedCnNumeralReplacements) {
      out = out.replaceAll(e.key, e.value);
    }
    return out;
  }
}
