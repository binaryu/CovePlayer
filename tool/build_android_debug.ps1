[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$configPath = Join-Path $repoRoot 'config\cove_config.json'

if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
    throw "缺少本地服务配置文件：$configPath"
}

try {
    $configRoot = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
} catch {
    throw "无法解析本地服务配置文件：$configPath"
}
if ($null -eq $configRoot -or $configRoot -isnot [pscustomobject]) {
    throw "本地服务配置文件必须是 JSON 对象：$configPath"
}

function Get-ConfigSection {
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Root,
        [Parameter(Mandatory)]
        [string]$Name
    )

    $property = $Root.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) {
        return [pscustomobject]@{}
    }
    if ($property.Value -isnot [pscustomobject]) {
        throw "配置节点必须是 JSON 对象：$Name"
    }
    return $property.Value
}

function Get-ConfigString {
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Section,
        [Parameter(Mandatory)]
        [string]$Name,
        [Parameter(Mandatory)]
        [string]$Path
    )

    $property = $Section.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) {
        return ''
    }
    if ($property.Value -isnot [string]) {
        throw "配置项必须是字符串：$Path"
    }
    return $property.Value.Trim()
}

$tmdbConfig = Get-ConfigSection -Root $configRoot -Name 'tmdb'
$dandanConfig = Get-ConfigSection -Root $configRoot -Name 'dandanPlay'
$sentryConfig = Get-ConfigSection -Root $configRoot -Name 'sentry'
$traktConfig = Get-ConfigSection -Root $configRoot -Name 'trakt'
$simklConfig = Get-ConfigSection -Root $configRoot -Name 'simkl'
$tmdbToken = Get-ConfigString -Section $tmdbConfig -Name 'readAccessToken' -Path 'tmdb.readAccessToken'
$dandanBaseUrl = Get-ConfigString -Section $dandanConfig -Name 'baseUrl' -Path 'dandanPlay.baseUrl'
$dandanAppId = Get-ConfigString -Section $dandanConfig -Name 'appId' -Path 'dandanPlay.appId'
$dandanAppSecret = Get-ConfigString -Section $dandanConfig -Name 'appSecret' -Path 'dandanPlay.appSecret'
$sentryDsn = Get-ConfigString -Section $sentryConfig -Name 'dsn' -Path 'sentry.dsn'
$traktClientId = Get-ConfigString -Section $traktConfig -Name 'clientId' -Path 'trakt.clientId'
$traktClientSecret = Get-ConfigString -Section $traktConfig -Name 'clientSecret' -Path 'trakt.clientSecret'
$simklClientId = Get-ConfigString -Section $simklConfig -Name 'clientId' -Path 'simkl.clientId'
if ([bool]$traktClientId -ne [bool]$traktClientSecret) {
    throw 'Trakt 配置需要同时填写 trakt.clientId 和 trakt.clientSecret。'
}

if ([string]::IsNullOrWhiteSpace($dandanBaseUrl)) {
    $dandanBaseUrl = 'https://api.dandanplay.net'
}
if ([string]::IsNullOrWhiteSpace($dandanAppId) -or
    [string]::IsNullOrWhiteSpace($dandanAppSecret)) {
    throw '私有 Android Debug 构建要求配置 dandanPlay.appId 和 dandanPlay.appSecret。'
}

$services = @{
    tmdb = @{ readAccessToken = $tmdbToken }
    dandanPlay = @{ baseUrl = $dandanBaseUrl; appId = $dandanAppId; appSecret = $dandanAppSecret }
    trakt = @{ clientId = $traktClientId; clientSecret = $traktClientSecret }
    simkl = @{ clientId = $simklClientId }
    sentry = @{ dsn = $sentryDsn }
}

$bundlePath = Join-Path ([IO.Path]::GetTempPath()) "$([guid]::NewGuid()).json"
Push-Location $repoRoot
try {
    $services | ConvertTo-Json -Compress | dart tool/seal_services.dart $bundlePath --stdin
    if ($LASTEXITCODE -ne 0) { throw '服务配置打包失败。' }
    $dartDefines = @("--dart-define-from-file=$bundlePath")
    & flutter build apk --debug --no-pub @dartDefines
    if ($LASTEXITCODE -ne 0) {
        throw 'Android Debug 构建失败。'
    }
} finally {
    Pop-Location
    if (Test-Path -LiteralPath $bundlePath) { Remove-Item -LiteralPath $bundlePath }
}

Write-Host "Android Debug APK 已生成：$repoRoot\build\app\outputs\flutter-apk\app-debug.apk"
