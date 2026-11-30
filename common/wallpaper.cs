// arch-like-windows: the Windows wallpaper API (IDesktopWallpaper) for PowerShell. Loaded with Add-Type.
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

namespace ArchLike {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }

  [ComImport, Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IDesktopWallpaper {
    void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID, [MarshalAs(UnmanagedType.LPWStr)] string wallpaper);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetMonitorDevicePathAt(uint monitorIndex);
    uint GetMonitorDevicePathCount();
    RECT GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string monitorID);
    void SetBackgroundColor(uint color);
    uint GetBackgroundColor();
    void SetPosition(int position);
    int GetPosition();
    void SetSlideshow(IntPtr items);
    IntPtr GetSlideshow();
    void SetSlideshowOptions(int options, uint slideshowTick);
    void GetSlideshowOptions(out int options, out uint slideshowTick);
    void AdvanceSlideshow([MarshalAs(UnmanagedType.LPWStr)] string monitorID, int direction);
    int GetStatus();
    void Enable([MarshalAs(UnmanagedType.Bool)] bool enable);
  }

  public class MonitorWallpaper {
    public string DevicePath; public string Wallpaper;
    public int Left, Top, Width, Height;
  }

  public static class Wallpaper {
    static IDesktopWallpaper Create() {
      return (IDesktopWallpaper)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("C2CF3110-460E-4fc1-B9D0-8A1C0C9CC4BD")));
    }

    static void Release(object o) { if (o != null && Marshal.IsComObject(o)) Marshal.ReleaseComObject(o); }

    // Same picture on every monitor, "Fill" position. Stops a Windows slideshow.
    public static void SetAll(string path) {
      var dw = Create();
      try {
        dw.SetPosition(4);                 // DWPOS_FILL
        dw.SetWallpaper(null, path);       // null monitor = all monitors
      } finally { Release(dw); }
    }


    // For uninstall: put back one monitor's wallpaper and the position (fill, fit, ...)
    public static void SetFor(string monitorId, string path) {
      var dw = Create();
      try { dw.SetWallpaper(monitorId, path); } finally { Release(dw); }
    }
    public static int GetPosition() { var dw = Create(); try { return dw.GetPosition(); } finally { Release(dw); } }
    public static void SetPosition(int position) { var dw = Create(); try { dw.SetPosition(position); } finally { Release(dw); } }

    // Current wallpaper and rectangle of every connected monitor
    public static MonitorWallpaper[] GetMonitors() {
      var dw = Create(); var list = new List<MonitorWallpaper>();
      try {
      uint n = dw.GetMonitorDevicePathCount();
      for (uint i = 0; i < n; i++) {
        string id = dw.GetMonitorDevicePathAt(i);
        RECT r;
        try { r = dw.GetMonitorRECT(id); } catch (COMException) { continue; }   // monitor not connected
        string wp = ""; try { wp = dw.GetWallpaper(id) ?? ""; } catch (COMException) { }
        list.Add(new MonitorWallpaper { DevicePath = id, Wallpaper = wp, Left = r.Left, Top = r.Top, Width = r.Right - r.Left, Height = r.Bottom - r.Top });
      }
      } finally { Release(dw); }   // release at once: this is called often
      return list.ToArray();
    }
  }
}
