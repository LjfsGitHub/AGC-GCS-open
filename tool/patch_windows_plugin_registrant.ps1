# Patches generated_plugin_registrant.cc — same behavior as
# patch_windows_plugin_registrant.dart. Used from CMake when dart.exe is not on PATH.
# 默认写入源文件；CMake 可传 -OutputPath 写到 build 目录，避免 IDE 锁定源文件。

param(
    [string]$SourcePath = "",
    [string]$OutputPath = ""
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$source = if ($SourcePath) { $SourcePath } else { Join-Path $root "windows\flutter\generated_plugin_registrant.cc" }
$output = if ($OutputPath) { $OutputPath } else { $source }
if (-not (Test-Path -LiteralPath $source)) {
    Write-Error "patch_windows_plugin_registrant: file not found: $source"
    exit 1
}

$marker = "// AGC_PATCH_WINDOWS_SPEECH_REGISTRATION"
if ((Test-Path -LiteralPath $output)) {
    $existing = [System.IO.File]::ReadAllText($output)
    if ($existing.Contains($marker)) {
        Write-Host "patch_windows_plugin_registrant: already patched, skipping ($output)."
        exit 0
    }
}

$text = [System.IO.File]::ReadAllText($source)

$flutterTtsPlain = @'
  FlutterTtsPluginRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("FlutterTtsPlugin"));
'@

$flutterTtsWrapped = @'
  try {
    FlutterTtsPluginRegisterWithRegistrar(
        registry->GetRegistrarForPlugin("FlutterTtsPlugin"));
  } catch (const winrt::hresult_error& e) {
    AgcLogWinRtFailure(L"FlutterTts", e);
  } catch (const std::exception& e) {
    AgcLogStdFailure(L"FlutterTts", e.what());
  } catch (...) {
    AgcLogUnknownFailure(L"FlutterTts");
  }
'@

$sttPlain = @'
  SpeechToTextWindowsRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("SpeechToTextWindows"));
'@

$sttWrapped = @'
  try {
    SpeechToTextWindowsRegisterWithRegistrar(
        registry->GetRegistrarForPlugin("SpeechToTextWindows"));
  } catch (const winrt::hresult_error& e) {
    AgcLogWinRtFailure(L"SpeechToTextWindows", e);
  } catch (const std::exception& e) {
    AgcLogStdFailure(L"SpeechToTextWindows", e.what());
  } catch (...) {
    AgcLogUnknownFailure(L"SpeechToTextWindows");
  }
'@

$flutterTtsPattern = '(?m)^  FlutterTtsPluginRegisterWithRegistrar\(\r?\n      registry->GetRegistrarForPlugin\("FlutterTtsPlugin"\)\);\r?$'
$sttPattern = '(?m)^  SpeechToTextWindowsRegisterWithRegistrar\(\r?\n      registry->GetRegistrarForPlugin\("SpeechToTextWindows"\)\);\r?$'

if (-not [regex]::IsMatch($text, $flutterTtsPattern) -or -not [regex]::IsMatch($text, $sttPattern)) {
    Write-Error "patch_windows_plugin_registrant: expected registrar calls not found; update patch script."
    exit 2
}

$headerInclude = '#include "generated_plugin_registrant.h"'
if (-not $text.Contains($headerInclude)) {
    Write-Error "patch_windows_plugin_registrant: missing generated_plugin_registrant.h include"
    exit 3
}

$inject = @"
$marker
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef _WINSOCKAPI_
#define _WINSOCKAPI_
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>

#include <winrt/base.h>

#include <cstdint>
#include <fstream>
#include <sstream>
#include <string>

namespace {

void AgcAppendPluginRegistrantLog(const std::wstring& line) {
  wchar_t localAppData[MAX_PATH];
  DWORD n = GetEnvironmentVariableW(L"LOCALAPPDATA", localAppData, MAX_PATH);
  if (n == 0 || n >= MAX_PATH) {
    return;
  }
  std::wstring dir = std::wstring(localAppData) + L"\\AGC";
  CreateDirectoryW(dir.c_str(), nullptr);
  std::wstring path = dir + L"\\plugin_registration.log";
  std::wofstream f(path, std::ios::app);
  if (!f.is_open()) {
    return;
  }
  SYSTEMTIME st{};
  GetLocalTime(&st);
  f << L"[" << st.wYear << L"-" << st.wMonth << L"-" << st.wDay << L" "
    << st.wHour << L":" << st.wMinute << L":" << st.wSecond << L"."
    << st.wMilliseconds << L"] " << line << L"\r\n";
}

std::wstring AgcUtf8ExceptionToW(const char* utf8) {
  if (!utf8) {
    return L"(null)";
  }
  int need = MultiByteToWideChar(CP_UTF8, 0, utf8, -1, nullptr, 0);
  if (need <= 0) {
    return L"(decode error)";
  }
  std::wstring out(static_cast<size_t>(need), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8, -1, &out[0], need);
  while (!out.empty() && out.back() == L'\0') {
    out.pop_back();
  }
  return out;
}

void AgcLogWinRtFailure(const wchar_t* plugin, const winrt::hresult_error& e) {
  std::wstringstream ss;
  ss << plugin << L" registration failed: HRESULT=0x" << std::hex << std::uppercase
     << static_cast<uint32_t>(e.code().value) << L" " << e.message().c_str();
  const std::wstring line = ss.str();
  OutputDebugStringW((line + L"\n").c_str());
  AgcAppendPluginRegistrantLog(line);
}

void AgcLogStdFailure(const wchar_t* plugin, const char* what) {
  std::wstring w = AgcUtf8ExceptionToW(what);
  std::wstring line = std::wstring(plugin) + L" registration failed (std::exception): " + w;
  OutputDebugStringW((line + L"\n").c_str());
  AgcAppendPluginRegistrantLog(line);
}

void AgcLogUnknownFailure(const wchar_t* plugin) {
  std::wstring line = std::wstring(plugin) + L" registration failed (non-WinRT exception)";
  OutputDebugStringW((line + L"\n").c_str());
  AgcAppendPluginRegistrantLog(line);
}

}  // namespace


"@

$text = $text.Replace("$headerInclude`r`n`r`n", "$headerInclude`r`n`r`n$inject")
if (-not $text.Contains($marker)) {
    $text = $text.Replace("$headerInclude`n`n", "$headerInclude`n`n$inject")
}
$text = [regex]::Replace($text, $flutterTtsPattern, ($flutterTtsWrapped -replace "`r?`n", [Environment]::NewLine))
$text = [regex]::Replace($text, $sttPattern, ($sttWrapped -replace "`r?`n", [Environment]::NewLine))
$outDir = Split-Path -Parent $output
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}
$utf8NoBom = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllText($output, $text, $utf8NoBom)
Write-Host "patch_windows_plugin_registrant: patched $output"
