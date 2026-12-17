[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$ReleaseDirectory,
    [Parameter(Mandatory)]
    [string]$ReleaseName,
    [Parameter(Mandatory)]
    [ValidatePattern('^[0-9]+[.][0-9]+[.][0-9]+(-dev[.][1-9][0-9]*|-[a-f0-9]{9})?$')]
    [string]$Version,
    [Parameter(Mandatory)]
    [ValidatePattern('^\d+$')]
    [string]$BuildNumber,
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z0-9_-]+$')]
    [string]$ReleaseStage,
    [Parameter(Mandatory)]
    [ValidateSet('signed', 'test-release')]
    [string]$AndroidSigning,
    [bool]$IncludeWindowsInstaller = $true,
    [string]$UpdateLogPath
)

$ErrorActionPreference = 'Stop'

$releaseRoot = (Resolve-Path -LiteralPath $ReleaseDirectory -ErrorAction Stop).Path
$noticeName = 'THIRD_PARTY_NOTICES.md'
$noticeSource = Join-Path (Split-Path -Parent $PSScriptRoot) "docs/$noticeName"
if (-not (Test-Path -LiteralPath $noticeSource -PathType Leaf)) {
    throw "缺少第三方许可证与归属清单：$noticeSource"
}
Copy-Item -LiteralPath $noticeSource -Destination (Join-Path $releaseRoot $noticeName) -Force
$licenseName = 'LICENSE'
Copy-Item -LiteralPath (Join-Path (Split-Path -Parent $PSScriptRoot) $licenseName) -Destination $releaseRoot -Force

$updateLogName = '更新日志.md'
$hasUpdateLog = -not [string]::IsNullOrWhiteSpace($UpdateLogPath)
if ($hasUpdateLog) {
    if (-not (Test-Path -LiteralPath $UpdateLogPath -PathType Leaf)) {
        throw "找不到更新日志文件：$UpdateLogPath"
    }
    $updateLogDestination = Join-Path $releaseRoot $updateLogName
    $updateLogSourceFullName = [System.IO.Path]::GetFullPath($UpdateLogPath)
    $updateLogDestinationFullName = [System.IO.Path]::GetFullPath($updateLogDestination)
    if (-not [string]::Equals(
        $updateLogSourceFullName,
        $updateLogDestinationFullName,
        [System.StringComparison]::OrdinalIgnoreCase
    )) {
        Copy-Item -LiteralPath $UpdateLogPath -Destination $updateLogDestination -Force
    }
}

$artifactSpecifications = @(
    [ordered]@{
        name = "CovePlayer_android_${ReleaseName}_arm64-v8a$(if ($AndroidSigning -eq 'test-release') { '-test-release' }).apk"
        platform = 'android'
        architecture = 'arm64-v8a'
        format = 'apk'
        portable = $false
    },
    [ordered]@{
        name = "CovePlayer_android-tv_${ReleaseName}_armeabi-v7a$(if ($AndroidSigning -eq 'test-release') { '-test-release' }).apk"
        platform = 'android-tv'
        architecture = 'armeabi-v7a'
        format = 'apk'
        portable = $false
    },
    [ordered]@{
        name = "CovePlayer_windows_${ReleaseName}_x64_portable.zip"
        platform = 'windows'
        architecture = 'x64'
        format = 'zip'
        portable = $true
    }
)
if ($IncludeWindowsInstaller) {
    $artifactSpecifications += [ordered]@{
        name = "CovePlayer_windows_${ReleaseName}_x64_installer.exe"
        platform = 'windows'
        architecture = 'x64'
        format = 'exe'
        portable = $false
    }
}

$expectedNames = @($artifactSpecifications | ForEach-Object { $_.name })
$metadataNames = @('RELEASE_NOTES.md', 'release-manifest.json', $noticeName, $licenseName)
if ($hasUpdateLog) {
    $metadataNames += $updateLogName
}
$actualNames = @(
    Get-ChildItem -LiteralPath $releaseRoot -File |
        Where-Object { $_.Name -notin $metadataNames } |
        ForEach-Object { $_.Name } |
        Sort-Object
)
$unexpected = Compare-Object -ReferenceObject ($expectedNames | Sort-Object) -DifferenceObject $actualNames
if ($unexpected) {
    throw "发布目录中的产物与预期清单不一致：$($unexpected | Out-String)"
}

$artifacts = foreach ($specification in $artifactSpecifications) {
    $path = Join-Path $releaseRoot $specification.name
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "缺少发布产物：$path"
    }
    $file = Get-Item -LiteralPath $path
    [ordered]@{
        name = $specification.name
        platform = $specification.platform
        architecture = $specification.architecture
        format = $specification.format
        portable = $specification.portable
        signing = if ($specification.platform -like 'android*') { $AndroidSigning } else { 'not-applicable' }
        sizeBytes = $file.Length
    }
}

$displayVersion = $ReleaseName
$manifest = [ordered]@{
    schemaVersion = 1
    product = 'CovePlayer'
    version = $Version
    buildNumber = $BuildNumber
    releaseStage = $ReleaseStage
    displayVersion = $displayVersion
    androidSigning = $AndroidSigning
    artifacts = @($artifacts)
    thirdPartyNotices = [ordered]@{
        name = $noticeName
    }
}
if ($hasUpdateLog) {
    $manifest['updateLog'] = [ordered]@{
        name = $updateLogName
    }
}
$manifestPath = Join-Path $releaseRoot 'release-manifest.json'
$manifest | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $manifestPath -Encoding utf8

$noteLines = [System.Collections.Generic.List[string]]::new()
$noteLines.Add("# CovePlayer $displayVersion")
$noteLines.Add('')
$noteLines.Add("Android signing: $AndroidSigning")
$noteLines.Add('')
$noteLines.Add('## 下载指引')
$noteLines.Add('')
$noteLines.Add('- Android 手机和平板请下载 ARM64 APK，要求 Android 8.0 或以上。')
$noteLines.Add('- Android TV 为预览版，32 位设备使用 ARMv7 APK，64 位系统使用 ARM64 APK。')
$noteLines.Add('- Windows x64 可选择安装程序或便携 ZIP。便携版请完整解压后运行。')
$noteLines.Add('')
$noteLines.Add('| 文件 | 平台 |')
$noteLines.Add('| --- | --- |')
foreach ($artifact in $artifacts) {
    $target = "$($artifact.platform) / $($artifact.architecture)"
    $noteLines.Add("| $($artifact.name) | $target |")
}
$noteLines.Add('')
$noteLines.Add('## Installation and rollback')
$noteLines.Add('')
if ($AndroidSigning -eq 'signed') {
    $noteLines.Add('- Android APKs are formal release artifacts. An in-place upgrade requires the same application id and signing key.')
} else {
    $noteLines.Add('- Android APKs are release-mode Beta artifacts using the fixed application id com.coveplayer.app and signed with the local debug certificate. They must not be used as an upgrade channel for formal releases because the test certificate differs from the formal release certificate.')
}
$noteLines.Add('- Extract the Windows ZIP as a whole. Its top-level directory contains the complete portable application layout.')
$noteLines.Add('- Keep THIRD_PARTY_NOTICES.md with the release. The same notice is also available from About > Open-source acknowledgements inside the app.')
$noteLines.Add('- CovePlayer never installs updates automatically. Roll back by selecting an earlier formally signed release from the release history.')
$notesPath = Join-Path $releaseRoot 'RELEASE_NOTES.md'
Set-Content -LiteralPath $notesPath -Value $noteLines -Encoding utf8

Write-Host "已生成发布清单和发布说明：$releaseRoot"
