# arch-like-windows wallpaper-clock: the resident part. Started at sign-in by the task "arch-like-windows-wallpaper-clock".
$ErrorActionPreference = 'Stop'
$mutex = New-Object Threading.Mutex($false, 'Local\arch-like-windows-wallpaper-clock')
if (-not $mutex.WaitOne(0)) { exit 0 }   # already running
$data = Join-Path $env:LOCALAPPDATA 'arch-like-windows'
New-Item -ItemType Directory -Force (Join-Path $data 'logs') | Out-Null
$files = 'clock.cs', 'placer.cs', 'wallpaper.cs', 'palette.cs' | ForEach-Object { Join-Path $PSScriptRoot $_ }
Add-Type -Path $files -ReferencedAssemblies System.Windows.Forms, System.Drawing, System.Web.Extensions
[ArchLike.ClockApp]::Run((Join-Path $PSScriptRoot 'config.json'), $data, (Join-Path $data 'logs\wallpaper-clock.log'))
$mutex.ReleaseMutex()
