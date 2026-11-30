# Unit test for tweaks/prompt/prompt.ps1: adding and removing the block gives back the profile byte for byte,
# whatever the profile ends with (no newline, LF, CRLF, BOM or not, empty, missing).
$ErrorActionPreference = 'Stop'
function Get-AlwDataRoot { [IO.Path]::GetTempPath() }
. (Join-Path $PSScriptRoot '../../tweaks/prompt/prompt.ps1')
$failed = 0
function Assert($cond, $msg) { if ($cond) { "  ok   $msg" } else { "  FAIL $msg"; $script:failed++ } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('alw-prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $tmp | Out-Null
try {
  $cases = [ordered]@{ 'no newline' = 'Set-Alias ll ls'; 'LF' = "a`nb`n"; 'CRLF' = "a`r`nb`r`n"; 'empty' = '' }
  foreach ($bom in $true, $false) {
    foreach ($k in $cases.Keys) {
      $f = Join-Path $tmp 'profile.ps1'
      [IO.File]::WriteAllText($f, $cases[$k], (New-Object Text.UTF8Encoding $bom))
      $before = [IO.File]::ReadAllBytes($f)
      $added = Add-AlwPromptBlock -ProfilePath $f
      Assert ([IO.File]::ReadAllText($f).Contains('arch-like-windows prompt')) "$k (BOM $bom): block added"
      Assert ($null -eq (Add-AlwPromptBlock -ProfilePath $f)) "$k (BOM $bom): not added twice"
      Remove-AlwPromptBlock -ProfilePath $f -ProfileExisted $true -Added $added
      $after = [IO.File]::ReadAllBytes($f)
      Assert ((Compare-Object $before $after -SyncWindow 0).Count -eq 0 -and $before.Length -eq $after.Length) "$k (BOM $bom): byte-identical after removal"
    }
  }
  $f = Join-Path $tmp 'new\profile.ps1'
  $added = Add-AlwPromptBlock -ProfilePath $f
  Remove-AlwPromptBlock -ProfilePath $f -ProfileExisted $false -Added $added
  Assert (-not (Test-Path $f)) 'a profile created by the tweak is removed again'
  $f = Join-Path $tmp 'edited.ps1'
  [IO.File]::WriteAllText($f, "x`r`n")
  [void](Add-AlwPromptBlock -ProfilePath $f)
  [IO.File]::WriteAllText($f, ([IO.File]::ReadAllText($f) -replace 'Invoke-Expression', 'Invoke-Expression # edited'))
  Remove-AlwPromptBlock -ProfilePath $f -ProfileExisted $true -Added 'not matching any more'
  Assert ([IO.File]::ReadAllText($f) -eq "x`r`n") 'a hand-edited block is still removed by its markers'
} finally { Remove-Item $tmp -Recurse -Force }
if ($failed) { "$failed failed"; exit 1 }
'all tests passed'; exit 0
