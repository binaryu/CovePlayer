[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$SourceDirectory,
    [Parameter(Mandatory)]
    [string]$OutputDirectory,
    [Parameter(Mandatory)]
    [string]$AppVersion,
    [Parameter(Mandatory)]
    [string]$OutputBaseFilename
)

$ErrorActionPreference = 'Stop'

$sourcePath = [System.IO.Path]::GetFullPath($SourceDirectory)
$outputPath = [System.IO.Path]::GetFullPath($OutputDirectory)
$scriptPath = Join-Path $PSScriptRoot 'windows_installer.iss'
$compilerCandidates = @(
    (Get-Command iscc -ErrorAction SilentlyContinue).Source,
    'C:\Program Files (x86)\Inno Setup 6\ISCC.exe',
    'C:\Program Files\Inno Setup 6\ISCC.exe'
) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and (Test-Path -LiteralPath $_ -PathType Leaf) }
$compiler = $compilerCandidates | Select-Object -First 1

if (-not $compiler) {
    throw '未找到 Inno Setup 6 编译器 ISCC.exe。请安装 Inno Setup 6 后重试。'
}
if (-not (Test-Path -LiteralPath $sourcePath -PathType Container)) {
    throw "找不到 Windows 构建目录：$sourcePath"
}
if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) {
    throw "找不到安装包脚本：$scriptPath"
}

New-Item -ItemType Directory -Force -Path $outputPath | Out-Null
& $compiler `
    "/DAppVersion=$AppVersion" `
    "/DSourceDir=$sourcePath" `
    "/DOutputDir=$outputPath" `
    "/DOutputBaseFilename=$OutputBaseFilename" `
    $scriptPath
if ($LASTEXITCODE -ne 0) {
    throw "Windows 安装包编译失败，退出码：$LASTEXITCODE"
}

$installerPath = Join-Path $outputPath "$OutputBaseFilename.exe"
if (-not (Test-Path -LiteralPath $installerPath -PathType Leaf)) {
    throw "安装包编译完成但未找到产物：$installerPath"
}
Write-Output $installerPath
