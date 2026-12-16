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

$dartDefines = @(
    "--dart-define=COVE_TMDB_READ_ACCESS_TOKEN=$tmdbToken"
    "--dart-define=COVE_DANDAN_PLAY_BASE_URL=$dandanBaseUrl"
    "--dart-define=COVE_DANDAN_PLAY_APP_ID=$dandanAppId"
    "--dart-define=COVE_DANDAN_PLAY_APP_SECRET=$dandanAppSecret"
    "--dart-define=COVE_SENTRY_DSN=$sentryDsn"
    "--dart-define=COVE_TRAKT_CLIENT_ID=$traktClientId"
    "--dart-define=COVE_TRAKT_CLIENT_SECRET=$traktClientSecret"
    "--dart-define=COVE_SIMKL_CLIENT_ID=$simklClientId"
)

Push-Location $repoRoot
try {
    & flutter build apk --debug --no-pub @dartDefines
    if ($LASTEXITCODE -ne 0) {
        throw 'Android Debug 构建失败。'
    }
} finally {
    Pop-Location
}

Write-Host "Android Debug APK 已生成：$repoRoot\build\app\outputs\flutter-apk\app-debug.apk"
