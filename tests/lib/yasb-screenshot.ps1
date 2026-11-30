# Test helper (desktop session): right-clicks an empty part of the YASB bar at (-X, -Y) and chooses "Take Screenshot"
# in the bar's context menu. Prints the new file in Pictures\YASB_Screenshots.
param([int]$X = 300, [int]$Y = 16)
. (Join-Path $PSScriptRoot 'ui.ps1')
$dir = Join-Path ([Environment]::GetFolderPath('MyPictures')) 'YASB_Screenshots'
$old = @(Get-ChildItem $dir -Filter *.png -ErrorAction SilentlyContinue | ForEach-Object FullName)
$before = Get-AlwTopWindows
[AlwUi]::Click($X, $Y, $true)
$menu = Wait-AlwNewWindow $before | Where-Object { $_.Current.ClassName -eq 'QMenu' } | Select-Object -First 1
if (-not $menu) { 'context menu did not open'; exit 1 }
$cond = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::NameProperty, 'Take Screenshot')
$item = $menu.FindFirst([Windows.Automation.TreeScope]::Descendants, $cond)
if (-not $item) { [System.Windows.Forms.SendKeys]::SendWait('{ESC}'); 'no "Take Screenshot" in the menu'; exit 1 }
Invoke-AlwClickAt $item.Current.BoundingRectangle
for ($i = 0; $i -lt 30; $i++) {
  Start-Sleep -Milliseconds 500
  $new = @(Get-ChildItem $dir -Filter *.png -ErrorAction SilentlyContinue | Where-Object { $old -notcontains $_.FullName })
  if ($new) { Start-Sleep -Milliseconds 500; "saved $($new[0].FullName)"; exit 0 }
}
'no new screenshot'; exit 1
