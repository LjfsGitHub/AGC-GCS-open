# USB / UVC video capture — required GStreamer plugins for AGC packaging.
# Dot-source from setup / stage / verify scripts.

$script:AgcGstUvcWindowsRequiredPlugins = @(
    'gstdirectshow.dll'   # dshowvideosrc (USB capture cards, webcams)
)

$script:AgcGstUvcWindowsRecommendedPlugins = @(
    'gstvideoconvertscale.dll',
    'gstvideoparsersbad.dll',
    'libav.dll',
    'gstplayback.dll',
    'gstcoreelements.dll',
    'gsttypefindfunctions.dll'
)

# Android universal static modules (libgst*.a) that must exist before ndk-build.
$script:AgcGstUvcAndroidRequiredStaticPlugins = @(
    'libgstandroidmedia.a'   # ahcsrc / MediaCodec (USB/external camera on Android)
)

function Test-AgcGstWindowsPluginDir {
    param(
        [Parameter(Mandatory = $true)][string]$PluginDir
    )
    if (-not (Test-Path -LiteralPath $PluginDir)) {
        return [pscustomobject]@{
            Ok = $false
            Missing = $script:AgcGstUvcWindowsRequiredPlugins
            Message = "Plugin directory not found: $PluginDir"
        }
    }
    $optionalDir = Join-Path (Split-Path -Parent $PluginDir) 'gstreamer-1.0-optional'
    $missing = @()
    foreach ($name in $script:AgcGstUvcWindowsRequiredPlugins) {
        $inMain = Test-Path -LiteralPath (Join-Path $PluginDir $name)
        $inOptional = Test-Path -LiteralPath (Join-Path $optionalDir $name)
        if (-not $inMain -and -not $inOptional) {
            $missing += $name
        }
    }
    [pscustomobject]@{
        Ok = ($missing.Count -eq 0)
        Missing = $missing
        Message = if ($missing.Count -eq 0) { 'OK' } else { "Missing: $($missing -join ', ')" }
    }
}

function Test-AgcGstAndroidArchRoot {
    param(
        [Parameter(Mandatory = $true)][string]$ArchRoot
    )
    $plugDir = Join-Path $ArchRoot 'lib\gstreamer-1.0'
    if (-not (Test-Path -LiteralPath $plugDir)) {
        return [pscustomobject]@{
            Ok = $false
            Missing = $script:AgcGstUvcAndroidRequiredStaticPlugins
            Message = "Missing directory: $plugDir"
        }
    }
    $missing = @()
    foreach ($name in $script:AgcGstUvcAndroidRequiredStaticPlugins) {
        if (-not (Test-Path -LiteralPath (Join-Path $plugDir $name))) {
            $missing += $name
        }
    }
    [pscustomobject]@{
        Ok = ($missing.Count -eq 0)
        Missing = $missing
        Message = if ($missing.Count -eq 0) { 'OK' } else { "Missing: $($missing -join ', ')" }
    }
}

function Test-AgcGstAndroidUniversalRoot {
    param(
        [Parameter(Mandatory = $true)][string]$UniversalRoot
    )
    $results = @()
    foreach ($pair in @(
            @{ GstArch = 'arm64'; Label = 'arm64-v8a' },
            @{ GstArch = 'armv7'; Label = 'armeabi-v7a' }
        )) {
        $archRoot = Join-Path $UniversalRoot $pair.GstArch
        $r = Test-AgcGstAndroidArchRoot -ArchRoot $archRoot
        $results += [pscustomobject]@{
            Abi = $pair.Label
            GstArch = $pair.GstArch
            Ok = $r.Ok
            Missing = $r.Missing
            Message = $r.Message
        }
    }
    [pscustomobject]@{
        Ok = ($results | Where-Object { -not $_.Ok }).Count -eq 0
        ArchResults = $results
    }
}
