# Scans every file that would be published (git tracked + untracked, not ignored) for personal data.
# Built-in checks: e-mail addresses, API-key-like strings, absolute user paths, image metadata (PNG text/EXIF chunks, JPEG EXIF/XMP).
# Personal words (user name, PC name, ...) live in a git-ignored list so they are never published themselves:
#   .privacy-words.local.txt   one entry per line; '#' starts a comment
#     word          case-insensitive literal to forbid
#     re:<regex>    regular expression to forbid
#     !<literal>    literal that is allowed even if a rule matches (e.g. a public handle)
# Usage: pwsh tools/check-privacy.ps1 [-RequireWordList] [-Exclude 'docs/*']
param(
  [string]$Root = (Split-Path $PSScriptRoot -Parent),
  [string]$WordList = '.privacy-words.local.txt',
  [switch]$RequireWordList,
  [string[]]$Exclude = @()
)
$ErrorActionPreference = 'Stop'
Set-Location $Root

$rules = [System.Collections.Generic.List[object]]::new()
function Add-Rule([string]$name, [string]$pattern) { $rules.Add([pscustomobject]@{ Name = $name; Re = [regex]::new($pattern, 'IgnoreCase') }) }
Add-Rule 'email' '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}'
Add-Rule 'api-key' '\b(sk-[A-Za-z0-9_-]{20,}|ghp_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{35}|xox[abpr]-[A-Za-z0-9-]{10,})'
Add-Rule 'secret-assignment' '(api[_-]?key|secret|token|password|passwd)["'']?\s*[:=]\s*["'']?[A-Za-z0-9_\-./+]{16,}'
Add-Rule 'windows-user-path' '[A-Za-z]:\\+Users\\+(?!Public\b|Default\b|<|%|\$|\{)[^\\\s"''`]+'
Add-Rule 'unix-home-path' '/(home|Users)/(?!<|\$|\{)[a-z_][a-z0-9_.-]*'
# a drive root alone ("C:\") is fine; a folder below it is reported
Add-Rule 'absolute-drive-path' '\b[A-Za-z]:\\+(?!Users\\|Program Files|Windows\\|Windows\b|ProgramData\\Microsoft)[^\s"''`<>|\\]+'

$allow = [System.Collections.Generic.List[string]]::new()
$allow.Add('git@github.com')   # ssh clone URLs in READMEs
$listPath = Join-Path $Root $WordList
if (Test-Path $listPath) {
  foreach ($line in Get-Content $listPath) {
    $t = $line.Trim()
    if (-not $t -or $t.StartsWith('#')) { continue }
    if ($t.StartsWith('!')) { $allow.Add($t.Substring(1)); continue }
    if ($t.StartsWith('re:')) { Add-Rule 'personal' $t.Substring(3); continue }
    Add-Rule 'personal' ([regex]::Escape($t))
  }
} elseif ($RequireWordList) {
  Write-Error "Word list '$WordList' not found. Create it (git-ignored) with your user name, PC name, etc."
}

function Test-Allowed([string]$text, [int]$index, [int]$length) {
  foreach ($a in $allow) {
    $start = [Math]::Max(0, $index - $a.Length)
    $window = $text.Substring($start, [Math]::Min($text.Length - $start, $length + 2 * $a.Length))
    $pos = $window.IndexOf($a, [StringComparison]::OrdinalIgnoreCase)
    while ($pos -ge 0) {
      $absStart = $start + $pos
      if ($absStart -le $index -and ($absStart + $a.Length) -ge ($index + $length)) { return $true }
      $pos = $window.IndexOf($a, $pos + 1, [StringComparison]::OrdinalIgnoreCase)
    }
  }
  return $false
}

function Get-ImageMetadataIssue([string]$path) {
  $b = [IO.File]::ReadAllBytes($path)
  $ext = [IO.Path]::GetExtension($path).ToLowerInvariant()
  if ($ext -eq '.png') {
    $i = 8
    while ($i + 8 -le $b.Length) {
      $len = ([int]$b[$i] -shl 24) -bor ([int]$b[$i + 1] -shl 16) -bor ([int]$b[$i + 2] -shl 8) -bor [int]$b[$i + 3]
      $type = [Text.Encoding]::ASCII.GetString($b, $i + 4, 4)
      if ($type -in 'tEXt', 'iTXt', 'zTXt', 'eXIf', 'tIME') { return "PNG chunk $type" }
      if ($type -eq 'IEND' -or $len -lt 0) { break }
      $i += 12 + $len
    }
  } elseif ($ext -in '.jpg', '.jpeg') {
    $i = 2
    while ($i + 4 -le $b.Length -and $b[$i] -eq 0xFF) {
      $marker = $b[$i + 1]
      if ($marker -eq 0xDA) { break }   # start of scan: no more metadata segments
      $len = ([int]$b[$i + 2] -shl 8) -bor [int]$b[$i + 3]
      if ($marker -eq 0xE1) { return 'JPEG APP1 (EXIF/XMP)' }
      if ($marker -eq 0xFE) { return 'JPEG comment' }
      $i += 2 + $len
    }
  }
  return $null
}

$files = @(git -c core.quotepath=off ls-files -co --exclude-standard) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) }
foreach ($pattern in $Exclude) { $files = $files | Where-Object { $_ -notlike $pattern } }
$binaryExt = '.png', '.jpg', '.jpeg', '.gif', '.ico', '.ttf', '.otf', '.woff', '.woff2', '.zip', '.exe', '.dll'
$findings = [System.Collections.Generic.List[string]]::new()

foreach ($f in $files) {
  $ext = [IO.Path]::GetExtension($f).ToLowerInvariant()
  if ($ext -in '.png', '.jpg', '.jpeg') {
    $issue = Get-ImageMetadataIssue $f
    if ($issue) { $findings.Add("${f}: image-metadata: $issue") }
    continue
  }
  if ($ext -in $binaryExt) { continue }
  # The path itself can leak a name too.
  $lines = @($f) + @(Get-Content -LiteralPath $f -Encoding UTF8)
  for ($n = 0; $n -lt $lines.Count; $n++) {
    $text = [string]$lines[$n]
    foreach ($r in $rules) {
      foreach ($m in $r.Re.Matches($text)) {
        if (Test-Allowed $text $m.Index $m.Length) { continue }
        $where = if ($n -eq 0) { 'path' } else { "line $n" }
        $findings.Add(('{0}:{1}: {2}: {3}' -f $f, $where, $r.Name, $m.Value))
      }
    }
  }
}

if ($findings.Count) {
  $findings | ForEach-Object { Write-Host $_ -ForegroundColor Red }
  Write-Host "check-privacy: $($findings.Count) finding(s) in $(@($files).Count) file(s)" -ForegroundColor Red
  exit 1
}
Write-Host "check-privacy: OK ($(@($files).Count) files)"
exit 0
