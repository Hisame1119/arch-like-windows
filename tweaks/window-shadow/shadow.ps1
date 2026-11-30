# Reads and sets "Show shadows under windows" through SystemParametersInfo (applies at once and is saved for the user).
function Initialize-AlwShadowApi {
  if (-not ('AlwShadowApi' -as [type])) {
    Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class AlwShadowApi {
  [DllImport("user32.dll", SetLastError = true)] static extern bool SystemParametersInfo(uint a, uint u, ref bool v, uint f);
  [DllImport("user32.dll", SetLastError = true)] static extern bool SystemParametersInfo(uint a, uint u, IntPtr v, uint f);
  public static bool Get() { bool v = false; SystemParametersInfo(0x1024 /* SPI_GETDROPSHADOW */, 0, ref v, 0); return v; }
  public static bool Set(bool on) { return SystemParametersInfo(0x1025 /* SPI_SETDROPSHADOW */, 0, on ? new IntPtr(1) : IntPtr.Zero, 0x1 | 0x2 /* UPDATEINIFILE | SENDCHANGE */); }
}
'@
  }
}
function Get-AlwWindowShadow { Initialize-AlwShadowApi; return [AlwShadowApi]::Get() }
function Set-AlwWindowShadow {
  param([bool]$On)
  Initialize-AlwShadowApi
  if (-not [AlwShadowApi]::Set($On)) { throw "SystemParametersInfo failed ($([Runtime.InteropServices.Marshal]::GetLastWin32Error()))" }
}
