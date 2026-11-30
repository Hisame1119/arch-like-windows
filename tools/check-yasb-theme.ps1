# Mechanical checks for a yasb-themes submission (plan section 4).
#   - the zip holds exactly config.yaml and styles.css
#   - styles.css has no @import and no url(...)
#   - every widget "type" is a YASB built-in (tools/yasb-builtin-widgets.txt, see update-yasb-widgets.ps1)
#   - no run of 5+ comment-only lines, no commented-out CSS rules or declarations
#   - every font-size in the bar is 11-16px (popups and menus may be larger), every bar height is 28-40px
# Usage: pwsh tools/check-yasb-theme.ps1 [-Path yasb-themes/arch-tonal] [-Zip <file.zip>]
param(
  [string]$Path = (Join-Path (Split-Path $PSScriptRoot -Parent) 'yasb-themes/arch-tonal'),
  [string]$Zip,
  [string]$WidgetList = (Join-Path $PSScriptRoot 'yasb-builtin-widgets.txt')
)
$ErrorActionPreference = 'Stop'
$problems = [System.Collections.Generic.List[string]]::new()
function Add-Problem([string]$msg) { $problems.Add($msg) }

if (-not $Zip -and -not (Test-Path (Join-Path $Path 'config.yaml')) -and -not (Test-Path (Join-Path $Path 'styles.css'))) {
  Write-Host "check-yasb-theme: no theme at '$Path' yet; nothing to check."
  exit 0
}

if ($Zip) {
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $z = [IO.Compression.ZipFile]::OpenRead((Resolve-Path $Zip))
  try {
    $names = @($z.Entries | ForEach-Object { $_.FullName }) | Sort-Object
    if (($names -join ',') -ne 'config.yaml,styles.css') { Add-Problem "zip: must contain exactly config.yaml and styles.css (has: $($names -join ', '))" }
    $read = { param($n) $e = $z.GetEntry($n); if ($e) { $r = New-Object IO.StreamReader($e.Open()); try { $r.ReadToEnd() } finally { $r.Dispose() } } }
    $yaml = & $read 'config.yaml'; $css = & $read 'styles.css'
  } finally { $z.Dispose() }
} else {
  $yaml = if (Test-Path (Join-Path $Path 'config.yaml')) { Get-Content -Raw (Join-Path $Path 'config.yaml') } else { Add-Problem 'config.yaml is missing'; '' }
  $css = if (Test-Path (Join-Path $Path 'styles.css')) { Get-Content -Raw (Join-Path $Path 'styles.css') } else { Add-Problem 'styles.css is missing'; '' }
}
if ($null -eq $yaml) { $yaml = '' }
if ($null -eq $css) { $css = '' }
$yamlLines = $yaml -split "`r?`n"
$cssLines = $css -split "`r?`n"

# --- CSS: external resources ---
for ($i = 0; $i -lt $cssLines.Count; $i++) {
  if ($cssLines[$i] -match '@import') { Add-Problem "styles.css:$($i + 1): @import is not allowed" }
  if ($cssLines[$i] -match '\burl\s*\(') { Add-Problem "styles.css:$($i + 1): url(...) is not allowed" }
}

# --- widget types ---
# The list is generated from the YASB source (update-yasb-widgets.ps1) and kept out of git; make it on first use.
if (-not (Test-Path $WidgetList)) { & (Join-Path $PSScriptRoot 'update-yasb-widgets.ps1') | Out-Null }
$builtin = @(Get-Content $WidgetList | Where-Object { $_ -and -not $_.StartsWith('#') })
for ($i = 0; $i -lt $yamlLines.Count; $i++) {
  if ($yamlLines[$i] -match '^\s*type:\s*["'']?([\w.]+)["'']?\s*(#.*)?$') {
    if ($builtin -notcontains $Matches[1]) { Add-Problem "config.yaml:$($i + 1): '$($Matches[1])' is not a YASB built-in widget" }
  }
}

# --- comments ---
function Test-CommentRun([string[]]$lines, [bool[]]$isComment, [string]$file) {
  $run = 0
  for ($i = 0; $i -le $lines.Count; $i++) {
    if ($i -lt $lines.Count -and $isComment[$i]) { $run++; continue }
    if ($run -ge 5) { Add-Problem "${file}:$($i - $run + 1): $run comment-only lines in a row (max 4)" }
    $run = 0
  }
}
$yamlComment = [bool[]]@($yamlLines | ForEach-Object { $_ -match '^\s*#' })
Test-CommentRun $yamlLines $yamlComment 'config.yaml'
$cssComment = New-Object bool[] $cssLines.Count
$inside = $false
for ($i = 0; $i -lt $cssLines.Count; $i++) {
  $l = $cssLines[$i]
  $stripped = $l
  if ($inside) {
    $end = $l.IndexOf('*/')
    if ($end -lt 0) { $cssComment[$i] = $true; continue }
    $stripped = $l.Substring($end + 2); $inside = $false
  }
  $stripped = [regex]::Replace($stripped, '/\*.*?\*/', '')
  $open = $stripped.IndexOf('/*')
  if ($open -ge 0) { $inside = $true; $stripped = $stripped.Substring(0, $open) }
  $cssComment[$i] = ($stripped.Trim() -eq '' -and $l.Trim() -ne '')
}
Test-CommentRun $cssLines $cssComment 'styles.css'
foreach ($m in [regex]::Matches($css, '/\*(.*?)\*/', 'Singleline')) {
  $body = $m.Groups[1].Value
  $line = ($css.Substring(0, $m.Index) -split "`n").Count
  if ($body -match '\{[^}]*\}' -or $body -match '(?m)^\s*-?[a-z][a-z-]*\s*:\s*[^;]+;') {
    Add-Problem "styles.css:${line}: commented-out CSS rule or declaration"
  }
}

# --- sizes ---
# Text in the bar must be 11-16px. Popups, menus, cards and separate windows (calendar, media panel, alarms...) may be larger.
$popup = '(?i)(menu|popup|card|calendar|dialog|window|tooltip|preview|launchpad|context|search|alarm|switcher)'
$noComments = [regex]::Replace($css, '/\*.*?\*/', { param($m) ($m.Value -replace '[^\n]', ' ') }, 'Singleline')
foreach ($rule in [regex]::Matches($noComments, '([^{}]+)\{([^{}]*)\}')) {
  $selector = $rule.Groups[1].Value.Trim()
  if ($selector -match $popup) { continue }
  foreach ($m in [regex]::Matches($rule.Groups[2].Value, 'font-size\s*:\s*([^;}\s]+)')) {
    $line = ($noComments.Substring(0, $rule.Groups[2].Index + $m.Index) -split "`n").Count
    $v = $m.Groups[1].Value
    if ($v -notmatch '^(\d+(\.\d+)?)px$') { Add-Problem "styles.css:${line}: font-size '$v' must be in px" }
    elseif ([double]$Matches[1] -lt 11 -or [double]$Matches[1] -gt 16) { Add-Problem "styles.css:${line}: font-size $v is outside 11-16px ($selector)" }
  }
}
$heights = 0
for ($i = 0; $i -lt $yamlLines.Count; $i++) {
  if ($yamlLines[$i] -match '^(\s*)dimensions:\s*$') {
    $indent = $Matches[1].Length
    for ($j = $i + 1; $j -lt $yamlLines.Count; $j++) {
      $l = $yamlLines[$j]
      if ($l.Trim() -eq '' -or $l -match '^\s*#') { continue }
      if (($l.Length - $l.TrimStart().Length) -le $indent) { break }
      if ($l -match '^\s*height:\s*["'']?(\d+)') {
        $heights++
        $h = [int]$Matches[1]
        if ($h -lt 28 -or $h -gt 40) { Add-Problem "config.yaml:$($j + 1): bar height $h is outside 28-40px" }
      }
    }
  }
}
if ($heights -eq 0) { Add-Problem 'config.yaml: no bar dimensions.height found' }

if ($problems.Count) {
  $problems | ForEach-Object { Write-Host $_ -ForegroundColor Red }
  Write-Host "check-yasb-theme: $($problems.Count) problem(s)" -ForegroundColor Red
  exit 1
}
Write-Host 'check-yasb-theme: OK'
exit 0
