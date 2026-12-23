import 'package:agc_flutter/l10n/app_localizations.dart';

/// 将后端 `/auth/*` 返回的 JSON `message`（简体中文）映射为当前语言的文案。
/// 未知文案返回 [fallback]（通常为通用提示）；若无服务端信息则用 fallback。
String localizedAuthApiSnack(
  AppLocalizations l10n,
  String? apiMessage,
  String fallback,
) {
  if (apiMessage == null || apiMessage.trim().isEmpty) return fallback;
  final raw = apiMessage.trim();
  final mapped = _mapKnown(l10n, raw);
  if (mapped != null) return mapped;
  if (raw.contains('60秒后再试')) {
    return l10n.authSendCodeTooFrequent;
  }
  return raw;
}

String? _mapKnown(AppLocalizations l10n, String raw) {
  switch (raw) {
    case '请提供邮箱/手机号和密码':
      return l10n.authProvideEmailPhonePassword;
    case '邮箱/手机号或密码错误':
      return l10n.authWrongCredentials;
    case '请输入正确的邮箱':
      return l10n.authEnterValidEmail;
    case '无效的 scene':
      return l10n.authInvalidScene;
    case '该邮箱已注册':
      return l10n.authEmailAlreadyRegistered;
    case '该手机号已注册':
      return l10n.authPhoneAlreadyRegistered;
    case '发送验证码失败':
      return l10n.authSendVerificationFailed;
    case '请输入邮箱':
      return l10n.authEnterEmail;
    case '邮箱格式不正确':
      return l10n.authInvalidEmailFormat;
    case '请输入验证码':
      return l10n.authEnterVerificationCode;
    case '验证码错误或已过期':
      return l10n.authVerificationWrongOrExpired;
    case '请输入正确的手机号':
      return l10n.authEnterValidPhone;
    case '请输入昵称':
      return l10n.authEnterNickname;
    case '密码至少6位':
      return l10n.authPasswordMinLength6;
    case '该用户名已注册':
      return l10n.authUsernameAlreadyRegistered;
    case '该昵称已被使用':
      return l10n.authNicknameTaken;
    case '注册失败':
      return l10n.authRegisterFailed;
    case '手机号无效':
      return l10n.authPhoneInvalid;
    case '请提供手机号和验证码':
      return l10n.authProvidePhoneAndCode;
    case '验证码已过期':
      return l10n.authVerificationExpired;
    case '登录失败':
      return l10n.authLoginFailed;
    case '该邮箱未注册':
      return l10n.authEmailNotRegistered;
    case '重置失败':
      return l10n.authResetFailed;
    case '发送过于频繁，请60秒后再试':
      return l10n.authSendCodeTooFrequent;
    case '请提供 refresh_token':
    case 'refresh_token 无效或已过期':
    case '无效的 refresh_token':
    case 'refresh_token 已失效':
      return l10n.authSessionExpired;
    case '请提供当前密码和新密码':
      return l10n.authProvideCurrentAndNewPassword;
    case '当前密码错误':
      return l10n.authCurrentPasswordWrong;
    case '新密码至少6位':
      return l10n.authNewPasswordMinLength6;
    case '请提供当前密码和新手机号':
      return l10n.authProvidePasswordAndNewPhone;
    case '密码错误':
      return l10n.authWrongPassword;
    case '请输入11位手机号':
      return l10n.authEnter11DigitPhone;
    case '该手机号已被其他账号使用':
      return l10n.authPhoneUsedByOtherAccount;
    default:
      return null;
  }
}
