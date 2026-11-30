# Self-test for tools/check-privacy.ps1: plants known leaks in a throwaway git repo and expects each to be reported.
# Usage: pwsh tests/tools/check-privacy.Tests.ps1
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot '../../tools/check-privacy.ps1'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('alw-priv-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $tmp | Out-Null
$failed = 0
function Assert($cond, $msg) { if ($cond) { "  ok   $msg" } else { "  FAIL $msg"; $script:failed++ } }
try {
  Push-Location $tmp
  git init -q
  Set-Content .gitignore 'words.txt'
  Set-Content words.txt @('jdoe', 'pc-0001', 're:\bsecretproject\d+\b', '!JDoePublic')
  # Samples are assembled at run time so this file does not trip the check itself.
  $mail = 'someone' + '@' + 'example.org'; $key = 'sk' + '-abcdefghijklmnopqrstuvwx'
  $winUser = 'C:' + '\Users\bob'; $home2 = '/' + 'home/alice'; $drive = 'D:' + '\Games'
  Set-Content leaks.txt @(
    "contact: $mail",
    "key = $key",
    "path $winUser\AppData",
    "path $home2/.config",
    "path $drive\thing",
    'by jdoe on pc-0001 for secretproject42'
  )
  Set-Content clean.txt @('C:\Users\Public\x', '$env:LOCALAPPDATA\arch-like-windows', 'C:\Program Files\YASB', 'by JDoePublic', '%USERPROFILE%\x', 'exec explorer C:\\')
  New-Item -ItemType Directory 'jdoe-notes' | Out-Null; Set-Content 'jdoe-notes/a.txt' 'x'
  $png = [byte[]](0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A) + [byte[]](0, 0, 0, 4) + [Text.Encoding]::ASCII.GetBytes('tEXtabcd') + [byte[]](0, 0, 0, 0) + [byte[]](0, 0, 0, 0) + [Text.Encoding]::ASCII.GetBytes('IEND') + [byte[]](0, 0, 0, 0)
  [IO.File]::WriteAllBytes((Join-Path $tmp 'shot.png'), $png)
  [IO.File]::WriteAllBytes((Join-Path $tmp 'photo.jpg'), [byte[]](0xFF, 0xD8, 0xFF, 0xE1, 0, 8, 0x45, 0x78, 0x69, 0x66, 0, 0, 0xFF, 0xDA))
  $out = & pwsh -NoProfile -File $script -Root $tmp -WordList words.txt -RequireWordList 2>&1 | Out-String
  $code = $LASTEXITCODE
  Assert ($code -eq 1) 'exit code 1 when leaks exist'
  foreach ($e in "email: $mail", "api-key: $key", "windows-user-path: $winUser", "unix-home-path: $home2",
                 "absolute-drive-path: $drive", 'personal: jdoe', 'personal: pc-0001', 'personal: secretproject42',
                 'jdoe-notes/a.txt:path', 'shot.png: image-metadata', 'photo.jpg: image-metadata') {
    Assert ($out.Contains($e)) "reports '$e'"
  }
  Assert (-not $out.Contains('clean.txt')) 'no false positives in clean.txt'
  Assert (-not $out.Contains('words.txt')) 'ignored word list is not scanned'
  Remove-Item leaks.txt, shot.png, photo.jpg; Remove-Item -Recurse jdoe-notes
  & pwsh -NoProfile -File $script -Root $tmp -WordList words.txt -RequireWordList | Out-Null
  Assert ($LASTEXITCODE -eq 0) 'exit code 0 when clean'
  & pwsh -NoProfile -File $script -Root $tmp -WordList missing.txt -RequireWordList 2>$null | Out-Null
  Assert ($LASTEXITCODE -ne 0) '-RequireWordList fails without the list'
} finally { Pop-Location; Remove-Item $tmp -Recurse -Force }
if ($failed) { "$failed failed"; exit 1 }
'all tests passed'; exit 0
