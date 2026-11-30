# Helpers shared by install.ps1 and uninstall.ps1 of wallpaper-sync (dot-source after common\backup.ps1 and common\service.ps1).
function Get-WsPaths {
  $dir = Join-Path (Get-AlwDataRoot) 'wallpaper-sync'
  [pscustomobject]@{
    Dir    = $dir
    Files  = @('agent.ps1', 'transition.cs', 'wallpaper.cs', 'palette.cs')   # the last two come from ..\common
    Config = Join-Path $dir 'config.json'
    State  = Join-Path $dir 'original.json'
    Colors = Join-Path (Get-AlwDataRoot) 'colors.json'
    Log    = Join-Path (Get-AlwDataRoot) 'logs\wallpaper-sync.log'
    Task   = 'arch-like-windows-wallpaper-sync'
  }
}


function Stop-WsAgent { Stop-AlwAgent -Name 'wallpaper-sync' -Script 'agent.ps1' }

function Get-WsLockScreenOriginal {
  try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.System.UserProfile.LockScreen, Windows.System.UserProfile, ContentType = WindowsRuntime]
    $u = [Windows.System.UserProfile.LockScreen]::OriginalImageFile
    if ($u -and $u.IsFile -and (Test-Path -LiteralPath $u.LocalPath)) { return $u.LocalPath }
  } catch { Write-Verbose "lock screen picture unknown: $_" }
  return $null
}
