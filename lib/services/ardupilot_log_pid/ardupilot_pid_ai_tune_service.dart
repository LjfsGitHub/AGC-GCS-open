import 'dart:convert';

import '../ai_assistant/yuanqi_api_service.dart';
import '../ai_assistant/models/yuanqi_response.dart';
import '../storage_service.dart';
import 'ardupilot_pid_tune_models.dart';

/// 调用云端 AI，请求结构化 PID 建议（解析失败返回 null）
class ArdupilotPidAiTuneService {
  ArdupilotPidAiTuneService._();

  static const int _kMaxAllParmKeys = 650;

  /// [parmWhitelistSummary] 档位 A：机型/滤波等少量 PARM，始终建议随 AI 请求发送。
  /// [allParmsPayload] 可选全量 PARM（已截断时含 `truncated`/`parm_count_original`）。
  /// [flightContext] 可选 MODE/VIBE/CTUN 聚合摘要。
  static Future<ArdupilotPidAiTuneResponse?> requestSuggestions({
    required Map<String, dynamic> metricsJson,
    required Map<String, double> currentPidParams,
    required Map<String, double> ruleSuggestedParams,
    required bool isCopter,
    String? vehicleHint,
    required Map<String, double> parmWhitelistSummary,
    Map<String, dynamic>? allParmsPayload,
    Map<String, dynamic>? flightContext,
  }) async {
    final vehicle = vehicleHint ?? (isCopter ? 'ArduCopter' : 'ArduPlane');
    final payloadMap = <String, dynamic>{
      'vehicle': vehicle,
      'metrics': metricsJson,
      'current_pid': currentPidParams,
      'rule_baseline': ruleSuggestedParams,
      'parm_whitelist_summary': parmWhitelistSummary,
    };
    if (allParmsPayload != null) {
      payloadMap['all_parms'] = allParmsPayload;
    }
    if (flightContext != null && flightContext.isNotEmpty) {
      payloadMap['flight_context'] = flightContext;
    }
    final payload = jsonEncode(payloadMap);

    final prompt = StringBuffer()
      ..writeln(
          '你是 ArduPilot 飞控调参助手。下面 JSON 为离线日志摘要指标、当前 PID 子集、本地规则引擎基准建议，以及可选的机型/全量参数/飞行段摘要（若有）。')
      ..writeln('请仅输出一段合法 JSON（不要 Markdown 代码块），格式严格如下：')
      ..writeln(
          '{"suggested_params":{"参数名":数值,...},"rationale":"中文简短理由","confidence":0到1的小数,"warnings":["可选"]}')
      ..writeln(
          '要求：suggested_params 的键必须来自 current_pid 的键的子集；数值为正且物理合理；在 rule_baseline 附近小幅修正。')
      ..writeln(
          '可选字段 all_parms、flight_context 仅作上下文，不得引入 current_pid 以外的新键到 suggested_params。')
      ..writeln('上下文 JSON：')
      ..writeln(payload);

    try {
      final storage = StorageService();
      await storage.init();
      final token = storage.getToken();
      if (token == null || token.isEmpty) {
        return null;
      }
      await YuanqiApiService.instance.initialize();
      final resp = await YuanqiApiService.instance.chatCompletions(
        prompt.toString(),
        useNewSession: true,
      );
      if (resp == null || resp.eventType == YuanqiEventType.error) {
        return null;
      }
      return ArdupilotPidAiTuneResponse.tryParse(resp.content);
    } catch (_) {
      return null;
    }
  }

  /// 按炸机/排查工作流（概况扫描 → 假设矩阵 → 中文结论）请求腾讯元器。
  /// 解析失败返回 null；不上传本地 RAG/技能文件。
  static Future<ArdupilotPidAiWorkflowResult?> requestWorkflowAnalysis({
    required Map<String, dynamic> metricsJson,
    required Map<String, double> currentPidParams,
    required Map<String, double> ruleSuggestedParams,
    required bool isCopter,
    String? vehicleHint,
    required Map<String, double> parmWhitelistSummary,
    Map<String, dynamic>? allParmsPayload,
    Map<String, dynamic>? flightContext,
    Map<String, dynamic>? localScan,
  }) async {
    final vehicle = vehicleHint ?? (isCopter ? 'ArduCopter' : 'ArduPlane');
    final payloadMap = <String, dynamic>{
      'vehicle': vehicle,
      'metrics': metricsJson,
      'current_pid': currentPidParams,
      'rule_baseline': ruleSuggestedParams,
      'parm_whitelist_summary': parmWhitelistSummary,
    };
    if (allParmsPayload != null) {
      payloadMap['all_parms'] = allParmsPayload;
    }
    if (flightContext != null && flightContext.isNotEmpty) {
      payloadMap['flight_context'] = flightContext;
    }
    if (localScan != null && localScan.isNotEmpty) {
      payloadMap['local_scan'] = localScan;
    }
    final payload = jsonEncode(payloadMap);

    final prompt = StringBuffer()
      ..writeln('你是 ArduPilot 飞行事故鉴定员，不是客服。用户要的是「炸机/失控/掉高到底是什么直接导致的」。')
      ..writeln('必须先证据后结论，但最后必须给出唯一主因，禁止含糊其辞。')
      ..writeln('工作流（按序，不可跳过）：')
      ..writeln('1) 概况扫描：机型、样本、最差轴、振动/尖峰、模式/事件。')
      ..writeln('2) 机理核对：只用提供的数据；禁止编造未出现的报文、时间戳或参数值。')
      ..writeln('3) 临界窗口：有 flight_context 就只围着那些时间点谈。')
      ..writeln('4) 假设矩阵：候选全部过一遍，标 support / weak / exclude。')
      ..writeln('5) 终局裁定：从矩阵里选出唯一直接原因，写清因果链与已排除项。')
      ..writeln('请仅输出一段合法 JSON（不要 Markdown 代码块），格式严格如下：')
      ..writeln(
          '{"outcome":"crash|loss_of_control|hard_landing|oscillation|no_incident|insufficient_data",'
          '"direct_cause":"直接原因是……，导致……",'
          '"one_line":"同 direct_cause，必须点名主因和后果",'
          '"causal_chain":["前置条件","触发动作/状态","飞控响应","运动结果","炸机或问题"],'
          '"primary_id":"h1",'
          '"overview":"飞行概况",'
          '"timeline":["关键节点"],'
          '"mechanism":"机理链：A 导致 B，B 导致 C，C 直接造成炸机/问题",'
          '"hypotheses":[{"id":"h1","title":"假设名","verdict":"support|weak|exclude",'
          '"evidence":"一条具体数据","action":"可执行动作","score":0.8}],'
          '"excluded":["已排除及其数据依据"],'
          '"suggestions":["针对主因的下一步"],'
          '"confidence":0.7}')
      ..writeln('硬性要求：')
      ..writeln('- direct_cause / one_line 必须是陈述句，格式「直接原因是X，导致Y」。X 要具体（如：零空速切 FBWA 过渡失败、偏航角速率失跟、空速低于 AIRSPEED_MIN 后 TECS 俯冲）。')
      ..writeln('- 禁止出现：可能、或许、似乎、大概、不排除、有待、建议进一步观察、多种因素、综合原因。')
      ..writeln('- 加重因素、操作失误、断链、低电只能当因果链节点，不能代替直接原因；断链若发生在姿态崩溃之后，必须排除为根因。')
      ..writeln('- hypotheses 至少 4 条；有且仅有 1 条 verdict=support，其 id 必须等于 primary_id，score≥0.65。其余必须 exclude 或 weak（weak 只能是加重因素，不是主因）。')
      ..writeln('- 覆盖：数据质量、跟踪误差、高频振动、尖峰/饱和；垂起必须裁定过渡/空速/Q_ASSIST 是否主因。')
      ..writeln('- 证据不够时 outcome=insufficient_data，但仍必须裁定「当前认定的直接原因」，并在 direct_cause 写清依据哪一条数据。')
      ..writeln('- 没有炸机迹象时 outcome=no_incident 或 oscillation，direct_cause 仍要点名当前问题的直接原因，不要改口成调参建议。')
      ..writeln('- 建议只针对已裁定的主因，小步可执行；不要引入 current_pid 以外的新参数名。')
      ..writeln('上下文 JSON：')
      ..writeln(payload);

    try {
      final storage = StorageService();
      await storage.init();
      final token = storage.getToken();
      if (token == null || token.isEmpty) {
        return null;
      }
      await YuanqiApiService.instance.initialize();
      final resp = await YuanqiApiService.instance.chatCompletions(
        prompt.toString(),
        useNewSession: true,
      );
      if (resp == null || resp.eventType == YuanqiEventType.error) {
        return null;
      }
      return ArdupilotPidAiWorkflowResult.tryParse(resp.content);
    } catch (_) {
      return null;
    }
  }

  /// 将末态 PARM 打包供 AI（键排序后截断至 [_kMaxAllParmKeys]）。
  static Map<String, dynamic> buildAllParmsPayload(Map<String, double> parms) {
    final keys = parms.keys.toList()..sort();
    final truncated = keys.length > _kMaxAllParmKeys;
    final slice = keys.take(_kMaxAllParmKeys);
    final m = <String, double>{};
    for (final k in slice) {
      m[k] = parms[k]!;
    }
    return <String, dynamic>{
      'truncated': truncated,
      'parm_count_original': keys.length,
      'parm_count_sent': m.length,
      'parms': m,
    };
  }
}
