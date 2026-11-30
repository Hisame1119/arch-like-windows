# arch-like-windows: helpers for components that run in the background (dot-source after backup.ps1).

function Register-AlwLogonTask {
  # A log-on task that runs a PowerShell script with no window (conhost --headless), at normal priority, not elevated.
  param([Parameter(Mandatory)][string]$ScriptPath, [Parameter(Mandatory)][string]$TaskName, [string]$Description = '')
  $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
  $arg = '--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $ScriptPath
  $taskAction = New-ScheduledTaskAction -Execute (Join-Path $env:WINDIR 'System32\conhost.exe') -Argument $arg
  $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
  $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
  # Priority 4 = normal (the default 7 would also slow down the script); no time limit for a resident process.
  $settings = New-ScheduledTaskSettingsSet -Priority 4 -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew
  Register-ScheduledTask -TaskName $TaskName -TaskPath '\' -Action $taskAction -Trigger $trigger -Principal $principal -Settings $settings -Description $Description -Force | Out-Null
}

function Stop-AlwAgent {
  # Asks a resident script to stop (event Local\arch-like-windows-<Name>-stop, same session), then ends any copy
  # still running in any session (matched by its installed path).
  param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$Script)
  try {
    $e = [Threading.EventWaitHandle]::OpenExisting("Local\arch-like-windows-$Name-stop")
    [void]$e.Set(); Start-Sleep -Seconds 2; [void]$e.Reset()
  } catch { Write-Verbose "$Name is not running in this session" }
  $pattern = "*arch-like-windows\$Name\$Script*"
  Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like $pattern } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}

function Install-AlwUserFont {
  # Installs a font file for the current user (no administrator rights), recording the original state first.
  param([Parameter(Mandatory)]$Tx, [Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$RegName)
  $name = Split-Path $Path -Leaf
  Backup-AlwFont $Tx -FileName $name -RegName $RegName
  $p = Get-AlwUserFontPaths $name
  New-Item -ItemType Directory -Force $p.Dir | Out-Null
  # The same font already installed: keep the file (a loaded font file is locked), only make sure it is registered.
  $same = (Test-Path $p.File) -and ((Get-FileHash $p.File).Hash -eq (Get-FileHash $Path).Hash)
  if (-not $same) {
    try { Copy-Item $Path $p.File -Force -ErrorAction Stop }
    catch [System.IO.IOException] {
      # a different build of the same font is loaded right now: keep it (same family name), do not fail the install
      Write-Warning "Font $name is in use; keeping the installed copy."
    }
  }
  if (-not (Test-Path $p.RegKey)) { New-Item $p.RegKey -Force | Out-Null }
  Set-ItemProperty $p.RegKey -Name $RegName -Value $p.File
  Initialize-AlwFontApi
  [void][AlwFontApi]::AddFontResource($p.File)
  [AlwFontApi]::Broadcast()
}
