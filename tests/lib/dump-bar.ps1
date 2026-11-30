# Debug helper (desktop session): lists the UI Automation elements of the YASB bar between x = -From and -To.
param([int]$From = 0, [int]$To = 400)
. (Join-Path $PSScriptRoot 'ui.ps1')
$fg = Add-Type -PassThru -Name AlwFg -Namespace Alw -MemberDefinition '[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow(); [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int n); [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, System.Text.StringBuilder s, int n);'
$h = $fg::GetForegroundWindow(); $t = New-Object Text.StringBuilder 256; $c = New-Object Text.StringBuilder 256
[void]$fg::GetWindowText($h, $t, 256); [void]$fg::GetClassName($h, $c, 256)
"foreground: '$t' class=$c"
foreach ($w in [Windows.Automation.AutomationElement]::RootElement.FindAll([Windows.Automation.TreeScope]::Children, [Windows.Automation.Condition]::TrueCondition)) {
  $r = $w.Current.BoundingRectangle
  if ($r.Y -gt 10 -or $r.Height -gt 60 -or $r.X -lt -5 -or $r.X -gt 20) { continue }
  "bar window '$($w.Current.Name)' $r"
  foreach ($e in $w.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)) {
    $er = $e.Current.BoundingRectangle
    if ($er.X -ge $From -and $er.X -le $To -and $er.Width -gt 0) { "   $($e.Current.ControlType.ProgrammaticName) '$($e.Current.Name)' class=$($e.Current.ClassName) $er" }
  }
}
