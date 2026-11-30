# Self-test for tools/check-yasb-theme.ps1 with the fixtures next to this file.
# Usage: pwsh tests/tools/check-yasb-theme.Tests.ps1
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot '../../tools/check-yasb-theme.ps1'
$fx = Join-Path $PSScriptRoot 'fixtures'
$failed = 0
function Assert($cond, $msg) { if ($cond) { "  ok   $msg" } else { "  FAIL $msg"; $script:failed++ } }
function Run([string[]]$a) { $o = & pwsh -NoProfile -File $script @a 2>&1 | Out-String; [pscustomobject]@{ Out = $o; Code = $LASTEXITCODE } }

$r = Run @('-Path', "$fx/yasb-good")
Assert ($r.Code -eq 0) "good theme passes ($($r.Out.Trim()))"

$r = Run @('-Path', "$fx/yasb-bad")
Assert ($r.Code -eq 1) 'bad theme fails'
foreach ($e in '@import is not allowed', 'url(...) is not allowed', "'yasb.my_custom.CustomThing' is not a YASB built-in",
               '5 comment-only lines', 'commented-out CSS rule', 'font-size 20px is outside', "font-size '1em' must be in px",
               'bar height 48 is outside') {
  Assert ($r.Out.Contains($e)) "reports: $e"
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('alw-yasb-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $tmp | Out-Null
try {
  $ok = Join-Path $tmp 'ok.zip'
  [IO.Compression.ZipFile]::CreateFromDirectory("$fx/yasb-good", $ok)
  $r = Run @('-Zip', $ok)
  Assert ($r.Code -eq 0) 'zip with exactly the two files passes'
  Copy-Item -Recurse "$fx/yasb-good" "$tmp/extra"; Set-Content "$tmp/extra/README.md" 'x'
  $bad = Join-Path $tmp 'extra.zip'
  [IO.Compression.ZipFile]::CreateFromDirectory("$tmp/extra", $bad)
  $r = Run @('-Zip', $bad)
  Assert ($r.Code -eq 1 -and $r.Out.Contains('must contain exactly config.yaml and styles.css')) 'zip with an extra file fails'
  $r = Run @('-Path', "$tmp/none")
  Assert ($r.Code -eq 0 -and $r.Out.Contains('nothing to check')) 'missing theme folder is skipped'
} finally { Remove-Item $tmp -Recurse -Force }
if ($failed) { "$failed failed"; exit 1 }
'all tests passed'; exit 0
