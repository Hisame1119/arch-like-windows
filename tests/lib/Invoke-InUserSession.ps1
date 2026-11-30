# Test helper: runs a PowerShell script in the signed-in user's desktop session through a temporary scheduled task,
# hidden (wscript + vbs, so no console window appears). Use it for what an ssh session cannot do:
# running without administrator rights (-Limited) or touching the visible desktop.
# Returns [pscustomobject]@{ ExitCode; Output }.
function Invoke-InUserSession {
  param(
    [Parameter(Mandatory)][string]$Script,
    [string[]]$Arguments = @(),
    [switch]$Limited,
    [int]$TimeoutSec = 120
  )
  $work = Join-Path ([IO.Path]::GetTempPath()) ('alw-session-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
  New-Item -ItemType Directory $work | Out-Null
  $out = Join-Path $work 'out.txt'; $codeFile = Join-Path $work 'code.txt'; $cmd = Join-Path $work 'run.cmd'; $vbs = Join-Path $work 'run.vbs'
  $argText = ($Arguments | ForEach-Object { '"' + $_ + '"' }) -join ' '
  Set-Content -Path $cmd -Encoding ASCII -Value @(
    '@echo off',
    ('powershell -NoProfile -ExecutionPolicy Bypass -File "{0}" {1} > "{2}" 2>&1' -f $Script, $argText, $out),
    ('>"{0}" echo %ERRORLEVEL%' -f $codeFile)
  )
  Set-Content -Path $vbs -Encoding ASCII -Value ('CreateObject("WScript.Shell").Run "cmd /c """"{0}""""", 0, True' -f $cmd)
  $name = 'alw-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
  $user = (Get-CimInstance Win32_ComputerSystem).UserName
  if (-not $user) { throw 'No user is signed in at the console.' }
  $level = if ($Limited) { 'Limited' } else { 'Highest' }
  $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel $level
  $action = New-ScheduledTaskAction -Execute (Join-Path $env:WINDIR 'System32\wscript.exe') -Argument ('"' + $vbs + '"')
  try {
    Register-ScheduledTask -TaskName $name -TaskPath '\' -Action $action -Principal $principal | Out-Null
    Start-ScheduledTask -TaskName $name
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while (-not (Test-Path $codeFile) -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 300 }
    if (-not (Test-Path $codeFile)) { throw "Timed out after $TimeoutSec s: $Script" }
    Start-Sleep -Milliseconds 200
    $text = if (Test-Path $out) { [IO.File]::ReadAllText($out, [Text.Encoding]::Default) } else { '' }
    return [pscustomobject]@{ ExitCode = [int]((Get-Content $codeFile -Raw).Trim()); Output = $text }
  } finally {
    Unregister-ScheduledTask -TaskName $name -TaskPath '\' -Confirm:$false -ErrorAction SilentlyContinue
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
  }
}
