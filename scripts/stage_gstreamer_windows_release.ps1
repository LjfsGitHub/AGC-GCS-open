# Stage a slim GStreamer runtime for Windows Release / Inno packaging.
# - Plugins: *.dll only (no .a import libs)
# - gstreamer/bin: *.dll only (no gst-launch etc.)
# - exe directory: minimal loader DLLs only (not full bin duplicate)
param(
    [Parameter(Mandatory = $true)]
    [string]$DestDir,
    [string]$GstRoot = $env:GSTREAMER_1_0_ROOT_MSVC_X86_64,
    [switch]$PruneOnly,
    # Keep every runtime DLL in gstreamer\bin. Default is to prune bin down to the
    # PE import closure of the shipped plugins + loader DLLs (155MB -> 15MB).
    [switch]$KeepFullGstBin
)

$ErrorActionPreference = 'Stop'

# Do NOT add a catch-all trap here. An earlier trap silently swallowed a
# parameter-binding failure and made every build ship the full 261-plugin
# GStreamer runtime (+153MB in the installer). Failures must be loud.

$DestDir = (Resolve-Path -LiteralPath $DestDir).Path

function Resolve-GstRoot {
    param([string]$Hint)
    $candidates = @(
        $Hint,
        $env:GSTREAMER_1_0_ROOT_MSVC_X86_64,
        [Environment]::GetEnvironmentVariable('GSTREAMER_1_0_ROOT_MSVC_X86_64', 'User'),
        'C:\Program Files\gstreamer\1.0\msvc_x86_64'
    ) | Where-Object { $_ -and $_.Trim() }
    foreach ($c in $candidates) {
        $hdr = Join-Path $c 'include\gstreamer-1.0\gst\gst.h'
        if (Test-Path -LiteralPath $hdr) { return $c }
    }
    return $null
}

function Get-LoaderDllNames {
    param([string]$BinDir)
    $default = @(
        'gstreamer-1.0-0.dll',
        'gstapp-1.0-0.dll',
        'gobject-2.0-0.dll',
        'glib-2.0-0.dll',
        'gstbase-1.0-0.dll',
        'gmodule-2.0-0.dll',
        'intl-8.dll',
        'ffi-7.dll',
        'pcre2-8-0.dll'
    )
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere)) { return $default }
    $vc = & $vswhere -latest -property installationPath 2>$null
    if (-not $vc) { return $default }
    $dumpbin = Get-ChildItem (Join-Path $vc 'VC\Tools\MSVC\*\bin\Hostx64\x64\dumpbin.exe') -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if (-not $dumpbin) { return $default }

    $seen = @{}
    $queue = [System.Collections.Queue]::new()
    foreach ($seed in @('gstreamer-1.0-0.dll', 'gstapp-1.0-0.dll', 'gobject-2.0-0.dll', 'glib-2.0-0.dll')) {
        $queue.Enqueue($seed)
    }
    while ($queue.Count -gt 0) {
        $name = [string]$queue.Dequeue()
        if ($seen.ContainsKey($name)) { continue }
        $path = Join-Path $BinDir $name
        if (-not (Test-Path -LiteralPath $path)) { continue }
        $seen[$name] = $true
        $out = & $dumpbin.FullName /dependents $path 2>&1
        foreach ($line in $out) {
            if ($line -notmatch '^\s+(\S+\.dll)') { continue }
            $dep = $Matches[1]
            if ($dep -match '^(?i)(api-ms-|KERNEL|USER32|MSVCP|VCRUN|WIN|WS2_|ADVAPI|OLE|SETUP|HID|DINPUT|XINPUT|dwmapi|GDI32|SHELL32)') { continue }
            if (Test-Path -LiteralPath (Join-Path $BinDir $dep)) {
                $queue.Enqueue($dep)
            }
        }
    }
    if ($seen.Count -lt 1) { return $default }
    return @($seen.Keys)
}

function Test-DangerousGstPlugin {
    param([string]$Name)
    $n = $Name.ToLowerInvariant()
    return $n -in @(
        'gstpython.dll',
        'gstdecklink.dll',
        'gstjack.dll',
        'gstges.dll',
        'gstnvcodec.dll',
        'gstd3d12.dll',
        'gstqsv.dll',
        'gstamfcodec.dll',
        'gstwebview2.dll',
        'gstasio.dll',
        'gstwinks.dll',
        'gstwinscreencap.dll',
        'gstndi.dll',
        'gstfrei0r.dll',
        'gstladspa.dll',
        'gstaws.dll',
        'gstelevenlabs.dll',
        'gstopengl.dll',
        'gstwebrtc.dll',
        'gstwebrtcdsp.dll',
        'gstwebrtchttp.dll',
        'gstwin32ipc.dll',
        'gstd3d.dll',
        'gstcamerabin.dll',
        'gstrfbsrc.dll'
    )
}

function Test-PlaybackGstPlugin {
    param([string]$Name)
    $n = $Name.ToLowerInvariant()
    return $n -in @(
        'gstcoreelements.dll',
        'gstapp.dll',
        'gstplayback.dll',
        'gsttypefindfunctions.dll',
        'gstpbtypes.dll',
        'gstrtsp.dll',
        'gstrtp.dll',
        'gstrtpmanager.dll',
        'gstrtpmanagerbad.dll',
        'gstudp.dll',
        'gsttcp.dll',
        'gstvideoparsersbad.dll',
        'gstvideoconvertscale.dll',
        'gstd3d11.dll',
        'gstopenh264.dll',
        'gstisomp4.dll',
        'gstautodetect.dll',
        'gstgio.dll',
        'gstmpegtsdemux.dll',
        'gstrawparse.dll',
        'gstlegacyrawparse.dll',
        'gstcodectimestamper.dll',
        'gstaudioconvert.dll',
        'gstaudioresample.dll',
        'gstaudioparsers.dll',
        'gstopus.dll',
        'gstopusparse.dll',
        'gstvolume.dll',
        'gstdirectshow.dll',
        'gstmediafoundation.dll'
    )
}

function Copy-DllsOnly {
    param([string]$SourceDir, [string]$TargetDir)
    if (-not (Test-Path -LiteralPath $SourceDir)) { return 0 }
    New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
    $count = 0
    Get-ChildItem -LiteralPath $SourceDir -Filter '*.dll' -File | ForEach-Object {
        if (Test-DangerousGstPlugin $_.Name) { return }
        Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $TargetDir $_.Name) -Force
        $count++
    }
    return $count
}

function Remove-ArtifactsUnder {
    param([string]$Root)
    if (-not (Test-Path -LiteralPath $Root)) { return }
    # NOTE: never pipe into Remove-Item. Local security policy rejects pipeline-bound
    # deletes with "Remove-Item: missing path operand"; always pass -LiteralPath explicitly.
    $files = Get-ChildItem -LiteralPath $Root -Recurse -File -ErrorAction SilentlyContinue
    foreach ($f in $files) {
        $drop = ($f.Extension -in '.pdb', '.a', '.off') -or
                ($f.Extension -eq '.exe' -and $f.Name -notmatch '^(?i)agc_flutter\.exe$')
        if ($drop) {
            Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
        }
    }
}

$gst = Resolve-GstRoot -Hint $GstRoot
$gstBin = if ($gst) { Join-Path $gst 'bin' } else { $null }
$gstPlugins = if ($gst) { Join-Path $gst 'lib\gstreamer-1.0' } else { $null }
$destGstBin = Join-Path $DestDir 'gstreamer\bin'
$destPlugins = Join-Path $DestDir 'gstreamer\lib\gstreamer-1.0'

$existingPlugins = 0
if (Test-Path -LiteralPath $destPlugins) {
    $existingPlugins = (Get-ChildItem -LiteralPath $destPlugins -Filter '*.dll' -File).Count
}
if ($PruneOnly -and $existingPlugins -lt 10 -and $gst) {
    Write-Host "Plugin DLLs missing ($existingPlugins); running full GStreamer stage instead of prune-only" -ForegroundColor Yellow
    $PruneOnly = $false
}

if (-not $PruneOnly) {
    if (-not $gst) {
        throw 'GSTREAMER_1_0_ROOT_MSVC_X86_64 not set or invalid; cannot stage GStreamer runtime.'
    }
    if ($gstBin) {
        $n = Copy-DllsOnly -SourceDir $gstBin -TargetDir $destGstBin
        Write-Host "Staged $n DLL(s) -> gstreamer\bin" -ForegroundColor Green
    }
    if ($gstPlugins) {
        $n = Copy-DllsOnly -SourceDir $gstPlugins -TargetDir $destPlugins
        Write-Host "Staged $n plugin DLL(s) -> gstreamer/lib/gstreamer-1.0" -ForegroundColor Green
    }
    if ($gstBin) {
        $loaders = Get-LoaderDllNames -BinDir $gstBin
        foreach ($dll in $loaders) {
            $src = Join-Path $gstBin $dll
            if (Test-Path -LiteralPath $src) {
                Copy-Item -LiteralPath $src -Destination (Join-Path $DestDir $dll) -Force
            }
        }
        Write-Host "Loader DLLs at exe root: $($loaders.Count)" -ForegroundColor Green
    }
}

# UVC enumeration requires DirectShow/MediaFoundation in the MAIN plugin dir.
# Keeping them only in -optional makes gst_device_monitor report no device.
$destOptional = Join-Path $DestDir 'gstreamer\lib\gstreamer-1.0-optional'
if ($gstPlugins) {
    New-Item -ItemType Directory -Path $destPlugins -Force | Out-Null
    New-Item -ItemType Directory -Path $destOptional -Force | Out-Null
    foreach ($dllName in @('gstdirectshow.dll', 'gstmediafoundation.dll')) {
        $src = Join-Path $gstPlugins $dllName
        if (Test-Path -LiteralPath $src) {
            Copy-Item -LiteralPath $src -Destination (Join-Path $destPlugins $dllName) -Force
            Copy-Item -LiteralPath $src -Destination (Join-Path $destOptional $dllName) -Force
            Write-Host "Staged $dllName -> gstreamer-1.0 (UVC enumeration)" -ForegroundColor Green
        }
    }
}
if (Test-Path -LiteralPath $destPlugins) {
    $removedExtra = 0
    Get-ChildItem -LiteralPath $destPlugins -Filter '*.dll' -File -ErrorAction SilentlyContinue | ForEach-Object {
        if (-not (Test-PlaybackGstPlugin $_.Name)) {
            Remove-Item -LiteralPath $_.FullName -Force
            $removedExtra++
        }
    }
    if ($removedExtra -gt 0) {
        Write-Host "Removed $removedExtra non-playback GStreamer plugin(s)" -ForegroundColor Yellow
    }
}
$gstRegistryDir = Join-Path $env:LOCALAPPDATA 'AGC\GStreamer'
if (Test-Path -LiteralPath $gstRegistryDir) {
    $bins = Get-ChildItem -LiteralPath $gstRegistryDir -Filter 'registry-*.bin' -File -ErrorAction SilentlyContinue
    foreach ($b in $bins) {
        Remove-Item -LiteralPath $b.FullName -Force -ErrorAction SilentlyContinue
    }
    Write-Host "Cleared GStreamer plugin registry cache" -ForegroundColor Yellow
}

Remove-ArtifactsUnder -Root (Join-Path $DestDir 'gstreamer')

if ($gstBin -and (Test-Path -LiteralPath $gstBin)) {
    $gstBinNames = [System.Collections.Generic.HashSet[string]]::new(
        [string[]](Get-ChildItem -LiteralPath $gstBin -Filter '*.dll' -File | ForEach-Object { $_.Name }),
        [StringComparer]::OrdinalIgnoreCase
    )
    $loaders = Get-LoaderDllNames -BinDir $gstBin
    $loaderSet = [System.Collections.Generic.HashSet[string]]::new(
        [string[]]$loaders,
        [StringComparer]::OrdinalIgnoreCase
    )
    $removedRoot = 0
    Get-ChildItem -LiteralPath $DestDir -Filter '*.dll' -File | ForEach-Object {
        if ($gstBinNames.Contains($_.Name) -and -not $loaderSet.Contains($_.Name)) {
            Remove-Item -LiteralPath $_.FullName -Force
            $removedRoot++
        }
    }
    if ($removedRoot -gt 0) {
        Write-Host "Removed $removedRoot redundant GStreamer DLL(s) from exe root" -ForegroundColor Yellow
    }
    foreach ($dll in $loaders) {
        $src = Join-Path $destGstBin $dll
        if (-not (Test-Path -LiteralPath $src)) { $src = Join-Path $gstBin $dll }
        $dst = Join-Path $DestDir $dll
        if ((Test-Path -LiteralPath $src) -and -not (Test-Path -LiteralPath $dst)) {
            Copy-Item -LiteralPath $src -Destination $dst -Force
        }
    }
}

# Prune gstreamer\bin to the PE import closure of the shipped plugins + loader DLLs.
# Derived with tools\gst_sdk\pe_closure.py: 130 DLLs (155MB) -> 30 reachable (15MB).
# Notes:
#  - libcrypto/libssl/libsrt/x265/avcodec/rsvg are only imported by plugins we do NOT
#    ship (gstdtls/gsthls/gstaes/libav/...), so plain RTSP/UVC/WFB never loads them.
#  - Removed files are moved OUTSIDE DestDir (Release\..\_gst_unused\bin) so Inno never
#    packs them; the SDK copy stays untouched, so this is fully reversible.
if (-not $KeepFullGstBin -and (Test-Path -LiteralPath $destGstBin)) {
    $binKeep = @(
        'ffi-7.dll', 'gio-2.0-0.dll', 'glib-2.0-0.dll', 'gmodule-2.0-0.dll', 'gobject-2.0-0.dll',
        'gstapp-1.0-0.dll', 'gstaudio-1.0-0.dll', 'gstbase-1.0-0.dll', 'gstcodecparsers-1.0-0.dll',
        'gstcodecs-1.0-0.dll', 'gstd3d11-1.0-0.dll', 'gstd3dshader-1.0-0.dll', 'gstdxva-1.0-0.dll',
        'gstmpegts-1.0-0.dll', 'gstnet-1.0-0.dll', 'gstpbutils-1.0-0.dll', 'gstreamer-1.0-0.dll',
        'gstriff-1.0-0.dll', 'gstrtp-1.0-0.dll', 'gstrtsp-1.0-0.dll', 'gstsdp-1.0-0.dll',
        'gsttag-1.0-0.dll', 'gstvideo-1.0-0.dll', 'gstwinrt-1.0-0.dll', 'intl-8.dll',
        'openh264-7.dll', 'opus-0.dll', 'orc-0.4-0.dll', 'pcre2-8-0.dll', 'z-1.dll'
    )
    $unusedDir = Join-Path (Split-Path -Parent $DestDir) '_gst_unused\bin'
    $movedBin = 0
    $freed = 0
    foreach ($f in (Get-ChildItem -LiteralPath $destGstBin -Filter '*.dll' -File -ErrorAction SilentlyContinue)) {
        if ($binKeep -contains $f.Name) { continue }
        if (-not (Test-Path -LiteralPath $unusedDir)) { New-Item -ItemType Directory -Path $unusedDir -Force | Out-Null }
        Move-Item -LiteralPath $f.FullName -Destination (Join-Path $unusedDir $f.Name) -Force
        $movedBin++
        $freed += $f.Length
    }
    if ($movedBin -gt 0) {
        Write-Host ("Pruned {0} unreachable bin DLL(s), freed {1} MB -> _gst_unused\bin" -f $movedBin, [math]::Round($freed / 1MB, 1)) -ForegroundColor Yellow
    }
    $missing = 0
    foreach ($k in $binKeep) {
        if (-not (Test-Path -LiteralPath (Join-Path $destGstBin $k))) {
            Write-Host "WARN: expected bin DLL missing after prune: $k" -ForegroundColor Yellow
            $missing++
        }
    }
    if ($missing -eq 0) {
        Write-Host "gstreamer\bin closure OK: $($binKeep.Count) DLLs kept" -ForegroundColor Green
    }
}

Remove-ArtifactsUnder -Root $DestDir

$pluginCount = 0
if (Test-Path -LiteralPath $destPlugins) {
    $pluginCount = (Get-ChildItem -LiteralPath $destPlugins -Filter '*.dll' -File).Count
}
$totalMb = [math]::Round((Get-ChildItem -LiteralPath $DestDir -Recurse -File | Measure-Object Length -Sum).Sum / 1MB, 1)
Write-Host "GStreamer slim staging done: $pluginCount plugin DLLs, Release total ~${totalMb} MB" -ForegroundColor Cyan

$manifest = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'gstreamer_uvc_plugin_manifest.ps1'
if ((Test-Path -LiteralPath $manifest) -and (Test-Path -LiteralPath $destPlugins)) {
    . $manifest
    $uvcCheck = Test-AgcGstWindowsPluginDir -PluginDir $destPlugins
    if ($uvcCheck.Ok) {
        Write-Host "USB/UVC: gstdirectshow.dll present in bundle" -ForegroundColor Green
    } else {
        throw "USB/UVC plugin missing in Release bundle: $($uvcCheck.Message). Re-run setup_gstreamer_windows.ps1 (full runtime MSI) then rebuild."
    }
}
