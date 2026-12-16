param(
  [string]$ShellExecutablePath = "",
  [string]$PlayerExecutablePath = "",
  [string]$OutputDirectory = "artifacts/windows_ui_matrix",
  [int]$Width = 1280,
  [int]$Height = 720,
  [switch]$AllViewports,
  [int]$OriginX = 20,
  [int]$OriginY = 20,
  [int]$ExpectedDpi = 0,
  [int]$ExpectedMonitorCount = 0,
  [ValidateSet("light", "dark")]
  [string]$PlayerTheme = "dark",
  [int]$FocusTabCount = 40,
  [string]$MediaPath = "",
  [string]$SubtitlePath = "",
  [switch]$EnableSoftwareRendering
)

$ErrorActionPreference = "Stop"
$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$pwsh = (Get-Command pwsh -ErrorAction Stop).Source
$shellCapture = Join-Path $scriptRoot "capture_windows_fixture.ps1"
$shellInteractions = Join-Path $scriptRoot "verify_windows_fixture_interactions.ps1"
$playerCapture = Join-Path $scriptRoot "capture_windows_player_fixture.ps1"

foreach ($path in @($shellCapture, $shellInteractions, $playerCapture)) {
  if (-not (Test-Path -LiteralPath $path)) {
    throw "Windows UI matrix helper not found: $path"
  }
}

if (-not [string]::IsNullOrWhiteSpace($ShellExecutablePath)) {
  $ShellExecutablePath = (Resolve-Path -LiteralPath $ShellExecutablePath -ErrorAction Stop).Path
}
if (-not [string]::IsNullOrWhiteSpace($PlayerExecutablePath)) {
  $PlayerExecutablePath = (Resolve-Path -LiteralPath $PlayerExecutablePath -ErrorAction Stop).Path
}
if (-not [string]::IsNullOrWhiteSpace($MediaPath)) {
  $MediaPath = (Resolve-Path -LiteralPath $MediaPath -ErrorAction Stop).Path
}
if (-not [string]::IsNullOrWhiteSpace($SubtitlePath)) {
  $SubtitlePath = (Resolve-Path -LiteralPath $SubtitlePath -ErrorAction Stop).Path
}

New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null

$viewports = if ($AllViewports) {
  @(
    [pscustomobject]@{ Label = "small"; Width = 960; Height = 600 },
    [pscustomobject]@{ Label = "reference"; Width = 1090; Height = 617 },
    [pscustomobject]@{ Label = "desktop"; Width = 1280; Height = 720 },
    [pscustomobject]@{ Label = "wide"; Width = 1600; Height = 900 }
  )
} else {
  @([pscustomobject]@{ Label = "requested"; Width = $Width; Height = $Height })
}

$results = [System.Collections.Generic.List[object]]::new()

function Invoke-MatrixCase {
  param(
    [string]$Name,
    [string]$Helper,
    [string]$CaseOutput,
    [string]$ExecutablePath,
    [int]$CaseWidth,
    [int]$CaseHeight,
    [string[]]$ExtraArguments = @()
  )

  $arguments = @(
    "-NoProfile", "-File", $Helper,
    "-OutputDirectory", $CaseOutput,
    "-Width", $CaseWidth,
    "-Height", $CaseHeight,
    "-OriginX", $OriginX,
    "-OriginY", $OriginY,
    "-ExpectedDpi", $ExpectedDpi,
    "-ExpectedMonitorCount", $ExpectedMonitorCount
  )
  if (-not [string]::IsNullOrWhiteSpace($ExecutablePath)) {
    $arguments += @("-ExecutablePath", $ExecutablePath)
  }
  if ($EnableSoftwareRendering) {
    $arguments += "-EnableSoftwareRendering"
  }
  $arguments += $ExtraArguments

  $output = @(& $pwsh @arguments 2>&1)
  if ($LASTEXITCODE -ne 0) {
    throw "Windows UI matrix case '$Name' failed:`n$($output -join [Environment]::NewLine)"
  }
  $results.Add([pscustomobject]@{
      Name = $Name
      Width = $CaseWidth
      Height = $CaseHeight
      Output = ($output -join [Environment]::NewLine)
    })
}

$shellCases = @(
  @{ Name = "fluent-home-online-light"; Page = "home"; State = "online"; Theme = "light" },
  @{ Name = "fluent-favorites-online-light"; Page = "favorites"; State = "online"; Theme = "light" },
  @{ Name = "fluent-aggregate-online-light"; Page = "aggregate"; State = "online"; Theme = "light" },
  @{ Name = "fluent-library-online-light"; Page = "library"; State = "online"; Theme = "light" },
  @{ Name = "fluent-search-online-light"; Page = "search"; State = "online"; Theme = "light" },
  @{ Name = "fluent-settings-search-light"; Page = "settingsSearch"; State = "online"; Theme = "light" },
  @{ Name = "fluent-detail-online-light"; Page = "detail"; State = "online"; Theme = "light" },
  @{ Name = "fluent-aggregate-offline-dark"; Page = "aggregate"; State = "offline"; Theme = "dark" },
  @{ Name = "fluent-favorites-empty-light"; Page = "favorites"; State = "emptyFavorites"; Theme = "light" },
  @{ Name = "fluent-settings-slow-dark"; Page = "settings"; State = "slowLoading"; Theme = "dark" },
  @{ Name = "fluent-detail-image-failure-light"; Page = "detail"; State = "imageFailure"; Theme = "light" },
  @{ Name = "fluent-server-edit-light"; Page = "serverEdit"; State = "online"; Theme = "light" },
  @{ Name = "fluent-server-routes-light"; Page = "serverRoutes"; State = "online"; Theme = "light" },
  @{ Name = "fluent-server-icons-light"; Page = "serverIcons"; State = "online"; Theme = "light" }
)

foreach ($viewport in $viewports) {
  foreach ($case in $shellCases) {
    $caseOutput = Join-Path $OutputDirectory ("shell_{0}_{1}" -f $viewport.Label, $case.Name)
    Invoke-MatrixCase `
      -Name ("shell/{0}/{1}" -f $viewport.Label, $case.Name) `
      -Helper $shellCapture `
      -CaseOutput $caseOutput `
      -ExecutablePath $ShellExecutablePath `
      -CaseWidth $viewport.Width `
      -CaseHeight $viewport.Height `
      -ExtraArguments @(
        "-Page", $case.Page,
        "-State", $case.State,
        "-Theme", $case.Theme
      )
  }

  $interactionOutput = Join-Path $OutputDirectory ("shell_{0}_fluent_interactions" -f $viewport.Label)
  Invoke-MatrixCase `
    -Name ("shell/{0}/fluent/interactions" -f $viewport.Label) `
    -Helper $shellInteractions `
    -CaseOutput $interactionOutput `
    -ExecutablePath $ShellExecutablePath `
    -CaseWidth $viewport.Width `
    -CaseHeight $viewport.Height

  $playerCases = @(
    @{ Name = "completion"; Arguments = @("-CompletionOnly", "-CompletionWaitSeconds", "12") },
    @{ Name = "error"; Arguments = @("-ErrorOnly", "-ErrorWaitMilliseconds", "700") },
    @{ Name = "danmaku"; Arguments = @("-DanmakuOnly") },
    @{ Name = "focus"; Arguments = @("-FocusOnly", "-FocusTabCount", $FocusTabCount) }
  )
  foreach ($case in $playerCases) {
    $caseOutput = Join-Path $OutputDirectory ("player_{0}_{1}" -f $viewport.Label, $case.Name)
    $arguments = @($case.Arguments)
    $arguments += @("-Theme", $PlayerTheme)
    if (-not [string]::IsNullOrWhiteSpace($MediaPath)) {
      $arguments += @("-MediaPath", $MediaPath)
    }
    if (-not [string]::IsNullOrWhiteSpace($SubtitlePath)) {
      $arguments += @("-SubtitlePath", $SubtitlePath)
    }
    Invoke-MatrixCase `
      -Name ("player/{0}/{1}" -f $viewport.Label, $case.Name) `
      -Helper $playerCapture `
      -CaseOutput $caseOutput `
      -ExecutablePath $PlayerExecutablePath `
      -CaseWidth $viewport.Width `
      -CaseHeight $viewport.Height `
      -ExtraArguments $arguments
  }
}

$summary = [pscustomobject]@{
  GeneratedAt = [DateTime]::UtcNow.ToString("o")
  ExpectedDpi = $ExpectedDpi
  ExpectedMonitorCount = $ExpectedMonitorCount
  PlayerTheme = $PlayerTheme
  OriginX = $OriginX
  OriginY = $OriginY
  SoftwareRendering = [bool]$EnableSoftwareRendering
  Cases = $results
}
$summaryPath = Join-Path $OutputDirectory "matrix_summary.json"
$summary | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $summaryPath -Encoding utf8
$summary | ConvertTo-Json -Depth 8
