import 'package:agc_flutter/l10n/app_localizations.dart';

import '../services/dtu_cloud_api_service.dart';
import '../utils/app_text.dart';

/// 将 DTU 云 API 异常（含服务端英文 message / code）映射为当前语言文案。
String localizeDtuCloudError(AppLocalizations l10n, Object error) {
  if (error is! DtuCloudApiException) return error.toString();
  final e = error;
  final code = e.code?.toUpperCase();
  final m = e.message.toLowerCase().trim();

  switch (code) {
    case 'CONFLICT':
      return AppText.ui('IMEI 已被绑定');
    case 'UNAUTHORIZED':
      return AppText.ui('模块令牌无效或未授权');
    case 'FORBIDDEN':
      if (m.contains('not registered') || m.contains('未授权') || m.contains('未注册')) {
        return AppText.ui('该 IMEI 未授权，请联系经销商');
      }
      if (m.contains('verify code') || m.contains('验证码')) {
        return AppText.ui('远程协助验证码无效');
      }
      if (m.contains('command')) return AppText.ui('命令不允许');
      return AppText.ui('IMEI 未绑定到用户');
    case 'RATE_LIMITED':
      return AppText.ui('远程协助验证码无效');
    case 'NOT_FOUND':
      if (m.contains('remote assist')) return l10n.dtuRemoteAssistNotEnabled;
      return AppText.ui('IMEI 绑定记录不存在');
    case 'BAD_REQUEST':
      if (m.contains('15 digit') || m.contains('15 位')) {
        return AppText.ui('IMEI 必须为 15 位数字');
      }
      if (m.contains('invalid imei')) return AppText.ui('IMEI 无效');
      if (m.contains('cmd required') || m.contains('命令不能为空')) {
        return AppText.ui('命令不能为空');
      }
      break;
    case 'UNAVAILABLE':
      if (m.contains('track')) return AppText.ui('轨迹存储未配置');
      if (m.contains('rankings')) return AppText.ui('排行榜未配置');
      return AppText.ui('管理通道离线');
    case 'REBOOT_UNVERIFIED':
      return AppText.ui('重启未验证（需管理通道在线确认）');
    case 'TIMEOUT':
      return AppText.ui('模块命令超时');
    case 'API_OUTDATED':
      return AppText.ui('客户端 API 版本过旧');
    case 'MGMT_OFFLINE':
      return AppText.ui('管理通道无法下发命令：云端未能将管理通道与当前数传 IP 配对。') +
          AppText.ui('请确认 DTU 通道2 已配置 :5002 且远程控制已开启，点击刷新后重试');
    case 'MGMT_BUSY':
      return AppText.ui('管理通道正忙（正在刷新模块状态），请稍候再试');
  }

  if (e.statusCode == 401 ||
      m.contains('invalid token') ||
      m.contains('missing bearer')) {
    return AppText.ui('模块令牌无效或未授权');
  }
  if (e.statusCode == 504 &&
      (m.contains('reboot') || m.contains('重启指令'))) {
    return AppText.ui('重启未验证（需管理通道在线确认）');
  }
  if (e.statusCode == 504 || m.contains('module command timeout') ||
      m.contains('模块命令超时')) {
    return AppText.ui('模块命令超时');
  }
  if (e.statusCode == 404 &&
      (m.contains('api outdated') || m.contains('版本过旧'))) {
    return AppText.ui('客户端 API 版本过旧');
  }
  if (e.statusCode == 503 &&
      (m.contains('mgmt channel') || m.contains('管理通道离线'))) {
    return AppText.ui('管理通道无法下发命令：云端未能将管理通道与当前数传 IP 配对。') +
        AppText.ui('请确认 DTU 通道2 已配置 :5002 且远程控制已开启，点击刷新后重试');
  }
  if ((e.statusCode == 502 || e.statusCode == 503) &&
      (m.contains('service unavailable') || m.contains('暂时不可用'))) {
    return '${AppText.ui('服务暂时不可用 (')}${e.statusCode ?? 0}${')'}';
  }

  if (m.contains('imei already bound')) return AppText.ui('IMEI 已被绑定');
  if (m.contains('imei not registered')) return AppText.ui('该 IMEI 未授权，请联系经销商');
  if (m.contains('imei must be 15') || m.contains('必须为 15 位')) {
    return AppText.ui('IMEI 必须为 15 位数字');
  }
  if (m.contains('invalid imei')) return AppText.ui('IMEI 无效');
  if (m.contains('binding not found')) return AppText.ui('IMEI 绑定记录不存在');
  if (m.contains('imei not bound')) return AppText.ui('IMEI 未绑定到当前用户');
  if (m.contains('cmd required') || m.contains('命令不能为空')) {
    return AppText.ui('命令不能为空');
  }
  if (m.contains('command not allowed')) return AppText.ui('该命令不允许');
  if (m.contains('track storage')) {
    return AppText.ui('轨迹存储未配置');
  }
  if (m.contains('rankings not configured')) {
    return AppText.ui('排行榜未配置');
  }
  if (m.contains('status response') || m.contains('查询状态响应异常')) {
    return AppText.ui('查询状态响应异常');
  }
  if (m.contains('command response') || m.contains('命令响应异常')) {
    return AppText.ui('命令响应异常');
  }
  if (m.contains('telemetry response') || m.contains('遥测响应异常')) {
    return AppText.ui('遥测响应异常');
  }
  if (m == 'request failed' || m == '请求失败') {
    return AppText.ui('请求失败');
  }

  return e.message;
}
