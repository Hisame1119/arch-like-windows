# Test helper (desktop session): prints visible top-level windows whose title starts with -Prefix: "<title> <left>,<top> <width>x<height>".
param([string]$Prefix = 'arch-like-windows')
Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public static class AlwWins {
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
  struct RECT { public int L, T, R, B; }
  public static List<string> List(string prefix) {
    SetProcessDPIAware();
    var res = new List<string>();
    EnumWindows((h, l) => {
      var sb = new StringBuilder(256); GetWindowText(h, sb, 256);
      string t = sb.ToString();
      if (t.StartsWith(prefix) && IsWindowVisible(h)) { RECT r; GetWindowRect(h, out r); res.Add(t + " " + r.L + "," + r.T + " " + (r.R - r.L) + "x" + (r.B - r.T)); }
      return true;
    }, IntPtr.Zero);
    return res;
  }
}
'@
[AlwWins]::List($Prefix)
