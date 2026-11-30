# Stops wallpaper-sync, removes it, and puts back the wallpaper (and lock screen picture) you had before install.ps1.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\common\backup.ps1')
. (Join-Path $PSScriptRoot '..\common\service.ps1')
. (Join-Path $PSScriptRoot 'service.ps1')
$component = 'wallpaper-sync'
$p = Get-WsPaths
Stop-WsAgent
$original = $null
if (Test-Path $p.State) { $original = Get-Content $p.State -Raw | ConvertFrom-Json }
if (-not (Invoke-AlwUninstall -Component $component)) { return }
if ($original) {
  Add-Type -Path (Join-Path $PSScriptRoot '..\common\wallpaper.cs')
  try {
    [ArchLike.Wallpaper]::SetPosition([int]$original.position)
    foreach ($m in @($original.monitors)) {
      if ($m.wallpaper -and (Test-Path -LiteralPath $m.wallpaper)) { [ArchLike.Wallpaper]::SetFor($m.id, $m.wallpaper) }
    }
    Write-Host "[$component] wallpaper restored."
  } catch { Write-Warning "[$component] could not restore the wallpaper: $_" }
  if ($original.lockScreen -and (Test-Path -LiteralPath $original.lockScreen)) {
    try {
      Add-Type -AssemblyName System.Runtime.WindowsRuntime
      $null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
      $null = [Windows.System.UserProfile.LockScreen, Windows.System.UserProfile, ContentType = WindowsRuntime]
      $ext = [System.WindowsRuntimeSystemExtensions].GetMethods()
      $op = $ext | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
      $act = $ext | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction' } | Select-Object -First 1
      $t = $op.MakeGenericMethod([Windows.Storage.StorageFile]).Invoke($null, @([Windows.Storage.StorageFile]::GetFileFromPathAsync($original.lockScreen)))
      [void]$t.Wait(10000)
      [void]$act.Invoke($null, @([Windows.System.UserProfile.LockScreen]::SetImageFileAsync($t.Result))).Wait(20000)
      Write-Host "[$component] lock screen picture restored."
    } catch { Write-Warning "[$component] could not restore the lock screen picture: $_" }
  }
}
