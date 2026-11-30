# Test helpers for the desktop session: mouse clicks and UI Automation on new popup windows (YASB menus and popups).
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms
if (-not ('AlwUi' -as [type])) {
  Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Threading;
public static class AlwUi {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  public static void Click(int x, int y, bool right) {
    SetCursorPos(x, y); Thread.Sleep(150);
    mouse_event(right ? 0x8u : 0x2u, 0, 0, 0, UIntPtr.Zero); Thread.Sleep(80);
    mouse_event(right ? 0x10u : 0x4u, 0, 0, 0, UIntPtr.Zero);
  }
}
'@
}
[void][AlwUi]::SetProcessDPIAware()

function Get-AlwTopWindows {
  @([Windows.Automation.AutomationElement]::RootElement.FindAll([Windows.Automation.TreeScope]::Children, [Windows.Automation.Condition]::TrueCondition) |
      ForEach-Object { $_.Current.NativeWindowHandle })
}

function Wait-AlwNewWindow([int[]]$Before, [int]$TimeoutMs = 3000) {
  # returns the top-level windows that appeared after $Before was taken
  $end = (Get-Date).AddMilliseconds($TimeoutMs)
  do {
    $new = @([Windows.Automation.AutomationElement]::RootElement.FindAll([Windows.Automation.TreeScope]::Children, [Windows.Automation.Condition]::TrueCondition) |
        Where-Object { $Before -notcontains $_.Current.NativeWindowHandle })
    if ($new) { Start-Sleep -Milliseconds 300; return $new }
    Start-Sleep -Milliseconds 150
  } while ((Get-Date) -lt $end)
  return @()
}

function Invoke-AlwClickAt([System.Windows.Rect]$r, [bool]$Right = $false) {
  [AlwUi]::Click([int]($r.X + $r.Width / 2), [int]($r.Y + $r.Height / 2), $Right)
}
