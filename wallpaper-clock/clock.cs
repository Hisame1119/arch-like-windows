// arch-like-windows wallpaper-clock: a large clock drawn on the wallpaper, one per monitor.
// - each clock is a click-through, frameless, transparent window just above the desktop (below every app and the taskbar)
// - position: ClockPlacer (placer.cs); it slides to the new place (about 0.7 s) when the wallpaper changes
// - time in the "primary" color, date in "on_surface", with a soft black shadow; the colon blinks with a fade
// - colors and the next wallpaper come from colors.json (wallpaper-sync) and its event; without it, from Windows
// - pauses its per-frame work while a full-screen app is in front
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace ArchLike {
  // A small window showing an image with alpha: no frame, click-through, not in the taskbar, never activated
  class LayeredWindow : Form {
    const int WS_EX_LAYERED = 0x80000, WS_EX_TRANSPARENT = 0x20, WS_EX_TOOLWINDOW = 0x80, WS_EX_NOACTIVATE = 0x8000000;
    public LayeredWindow(string title) { FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; StartPosition = FormStartPosition.Manual; Text = title; }
    protected override CreateParams CreateParams {
      get { var cp = base.CreateParams; cp.ExStyle |= WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE; return cp; }
    }
    protected override bool ShowWithoutActivation { get { return true; } }

    // Sends image, position and opacity (when the image changes)
    public void Put(Bitmap img, int x, int y, byte alpha) {
      IntPtr screenDc = Native.GetDC(IntPtr.Zero), memDc = Native.CreateCompatibleDC(screenDc);
      IntPtr hBmp = img.GetHbitmap(Color.FromArgb(0)), old = Native.SelectObject(memDc, hBmp);
      try {
        var size = new Native.SIZE { cx = img.Width, cy = img.Height };
        var src = new Native.POINT(); var dst = new Native.POINT { x = x, y = y };
        var blend = new Native.BLENDFUNCTION { BlendOp = 0, BlendFlags = 0, SourceConstantAlpha = alpha, AlphaFormat = 1 };
        Native.UpdateLayeredWindow(Handle, screenDc, ref dst, ref size, memDc, ref src, 0, ref blend, 2 /* ULW_ALPHA */);
      } finally {
        Native.SelectObject(memDc, old); Native.DeleteObject(hBmp); Native.DeleteDC(memDc); Native.ReleaseDC(IntPtr.Zero, screenDc);
      }
    }
    // Moves only (the image is not sent again; the compositor does the work)
    public void MoveTo(int x, int y, byte alpha) {
      var dst = new Native.POINT { x = x, y = y };
      var blend = new Native.BLENDFUNCTION { BlendOp = 0, BlendFlags = 0, SourceConstantAlpha = alpha, AlphaFormat = 1 };
      Native.UpdateLayeredWindowPos(Handle, IntPtr.Zero, ref dst, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, 0, ref blend, 2);
    }
    // Changes only the opacity (the colon blink uses just this)
    public void SetAlpha(byte alpha) {
      var blend = new Native.BLENDFUNCTION { BlendOp = 0, BlendFlags = 0, SourceConstantAlpha = alpha, AlphaFormat = 1 };
      Native.UpdateLayeredWindowAlpha(Handle, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, 0, ref blend, 2);
    }
    // Z order: right below "after"; with no "after", right above the desktop (Progman)
    public void PlaceBelow(IntPtr after) {
      if (after == IntPtr.Zero) {
        IntPtr progman = Native.FindWindow("Progman", null);
        after = progman == IntPtr.Zero ? IntPtr.Zero : Native.GetWindow(progman, 3 /* GW_HWNDPREV */);
        if (after == Handle) return;
        if (after == IntPtr.Zero) after = new IntPtr(1);   // HWND_BOTTOM
      }
      Native.SetWindowPos(Handle, after, 0, 0, 0, 0, 0x0001 | 0x0002 | 0x0010 /* NOSIZE|NOMOVE|NOACTIVATE */);
    }
  }

  // One clock per monitor: the body (without the colon) and a small window with only the colon.
  // Blinking only changes the small window opacity, so it costs almost no CPU.
  class ClockWindow : LayeredWindow {
    public ClockWindow() : base("arch-like-windows-clock") { }

    public string MonitorKey;      // "left,top"
    public string Wallpaper = "";
    public double PctX = 80, PctY = 22;
    public bool NoPosition;
    public Rectangle Area { get; set; }   // monitor bounds (a property: a struct field on a Form gives CS1690)

    public bool NeedsFade;         // position changed: slide to the new place on the next render
    Bitmap current, colonBmp;      // body image (no colon) and colon image
    Point colonOffset;             // colon image offset from the body
    LayeredWindow colonWin;
    byte colonAlpha = 255;
    int curX, curY;
    double fromX, fromY, toX, toY;
    Stopwatch moveClock;           // non-null while moving (ClockApp advances it per frame with StepMove)
    const int MoveMs = 700;        // about 0.7 s
    public bool Moving { get { return moveClock != null; } }

    public void ShowBoth() {
      Show(); PlaceBelow(IntPtr.Zero);
      if (colonWin == null) colonWin = new LayeredWindow("arch-like-windows-clock-colon");
      colonWin.Show();
      // colon window right above the body
      IntPtr above = Native.GetWindow(Handle, 3 /* GW_HWNDPREV */);
      if (above != colonWin.Handle) Native.SetWindowPos(colonWin.Handle, above /* IntPtr.Zero = HWND_TOP */, 0, 0, 0, 0, 0x0001 | 0x0002 | 0x0010);
    }
    public void HideBoth() { Hide(); if (colonWin != null) colonWin.Hide(); }

    // New image. With animate, slide from the current to the new place (colors change at once)
    public void SetImage(Bitmap body, Bitmap colon, Point colonAt, int x, int y, bool animate) {
      if (moveClock != null) { ReplaceBitmaps(body, colon, colonAt); toX = x; toY = y; PutAll(); return; }
      ReplaceBitmaps(body, colon, colonAt);
      if (!animate || current == null) { curX = x; curY = y; PutAll(); return; }
      PutAll();
      fromX = curX; fromY = curY; toX = x; toY = y;
      moveClock = Stopwatch.StartNew();
    }

    // Advances the slide by one frame (called once per screen refresh)
    public void StepMove() {
      if (moveClock == null) return;
      double k = Math.Min(1.0, moveClock.Elapsed.TotalMilliseconds / MoveMs);
      double e2 = k < 0.5 ? 4 * k * k * k : 1 - Math.Pow(-2 * k + 2, 3) / 2;   // ease-in-out (cubic)
      int nx = (int)Math.Round(fromX + (toX - fromX) * e2), ny = (int)Math.Round(fromY + (toY - fromY) * e2);
      if (nx != curX || ny != curY) {
        curX = nx; curY = ny;
        MoveTo(curX, curY, 255);
        if (colonWin != null) colonWin.MoveTo(curX + colonOffset.X, curY + colonOffset.Y, colonAlpha);
      }
      if (k >= 1.0) moveClock = null;
    }

    void ReplaceBitmaps(Bitmap body, Bitmap colon, Point colonAt) {
      if (current != null && current != body) current.Dispose();
      if (colonBmp != null && colonBmp != colon) colonBmp.Dispose();
      current = body; colonBmp = colon; colonOffset = colonAt;
    }

    void PutAll() {
      if (current == null) return;
      Put(current, curX, curY, 255);
      if (colonWin != null && colonBmp != null) colonWin.Put(colonBmp, curX + colonOffset.X, curY + colonOffset.Y, colonAlpha);
    }

    // Colon opacity (0..255); sends only the opacity
    public bool SetColonAlpha(byte a) {
      if (a == colonAlpha) return false;
      colonAlpha = a;
      if (colonWin != null && colonBmp != null) colonWin.SetAlpha(a);
      return true;
    }

    // Releases images and the colon window when closing
    protected override void Dispose(bool disposing) {
      if (disposing) {
        moveClock = null;
        if (current != null) { current.Dispose(); current = null; }
        if (colonBmp != null) { colonBmp.Dispose(); colonBmp = null; }
        if (colonWin != null) { colonWin.Close(); colonWin.Dispose(); colonWin = null; }
      }
      base.Dispose(disposing);
    }
  }

  static class Native {
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int x, y; }
    [StructLayout(LayoutKind.Sequential)] public struct SIZE { public int cx, cy; }
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential, Pack = 1)] public struct BLENDFUNCTION { public byte BlendOp, BlendFlags, SourceConstantAlpha, AlphaFormat; }
    [DllImport("user32.dll")] public static extern bool UpdateLayeredWindow(IntPtr hwnd, IntPtr hdcDst, ref POINT pptDst, ref SIZE psize, IntPtr hdcSrc, ref POINT pprSrc, int crKey, ref BLENDFUNCTION pblend, int dwFlags);
    [DllImport("user32.dll", EntryPoint = "UpdateLayeredWindow")] public static extern bool UpdateLayeredWindowPos(IntPtr hwnd, IntPtr hdcDst, ref POINT pptDst, IntPtr psize, IntPtr hdcSrc, IntPtr pprSrc, int crKey, ref BLENDFUNCTION pblend, int dwFlags);
    [DllImport("user32.dll", EntryPoint = "UpdateLayeredWindow")] public static extern bool UpdateLayeredWindowAlpha(IntPtr hwnd, IntPtr hdcDst, IntPtr pptDst, IntPtr psize, IntPtr hdcSrc, IntPtr pprSrc, int crKey, ref BLENDFUNCTION pblend, int dwFlags);
    [DllImport("user32.dll")] public static extern IntPtr GetDC(IntPtr hWnd);
    [DllImport("dwmapi.dll")] public static extern int DwmFlush();
    [DllImport("user32.dll")] public static extern int ReleaseDC(IntPtr hWnd, IntPtr hDC);
    [DllImport("gdi32.dll")] public static extern IntPtr CreateCompatibleDC(IntPtr hDC);
    [DllImport("gdi32.dll")] public static extern bool DeleteDC(IntPtr hdc);
    [DllImport("gdi32.dll")] public static extern IntPtr SelectObject(IntPtr hDC, IntPtr hObject);
    [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr hObject);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT r);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr hWnd, System.Text.StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  }

  public static class ClockApp {
    static string dataRoot, logPath, positionsPath, cachePath, colorsPath;
    static string timeFormat = "HH:mm", dateFormat = "M/d ddd";
    static System.Globalization.CultureInfo culture = System.Globalization.CultureInfo.InvariantCulture;
    static readonly List<ClockWindow> windows = new List<ClockWindow>();
    static string primary = "#d0bcff", onSurface = "#e6e1e5";
    static string colorsSource = "";
    static string lastMinute = "";
    static volatile bool paused, animating;
    static int framePending;
    const int ColonHoldMs = 500;   // the colon stays fully visible for the first half of every second, then fades out and back
    static Font timeFont, dateFont;
    static readonly System.Drawing.Text.PrivateFontCollection regularFonts = new System.Drawing.Text.PrivateFontCollection();
    static readonly System.Drawing.Text.PrivateFontCollection boldFonts = new System.Drawing.Text.PrivateFontCollection();
    static Control ui;
    static Size clockSize;
    static string lastApiWalls = "";
    const int Pad = 24;

    static void Log(string m) {
      try {
        var fi = new FileInfo(logPath);
        if (fi.Exists && fi.Length > 1024 * 1024) { File.Copy(logPath, logPath + ".1", true); File.Delete(logPath); }
        File.AppendAllText(logPath, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss ") + m + Environment.NewLine);
      } catch { }
    }

    // config.json: { "timeFormat": "HH:mm", "dateFormat": "M/d ddd", "culture": "en-US" }
    public static void Run(string configFile, string dataDir, string logFile) {
      dataRoot = dataDir; logPath = logFile;
      positionsPath = Path.Combine(Path.GetDirectoryName(configFile), "positions.json");
      cachePath = Path.Combine(dataRoot, "clock-cache.json");
      colorsPath = Path.Combine(dataRoot, "colors.json");
      try {
        var cfg = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(File.ReadAllText(configFile));
        if (cfg.ContainsKey("timeFormat")) timeFormat = (string)cfg["timeFormat"];
        if (cfg.ContainsKey("dateFormat")) dateFormat = (string)cfg["dateFormat"];
        if (cfg.ContainsKey("culture") && !string.IsNullOrEmpty((string)cfg["culture"])) culture = new System.Globalization.CultureInfo((string)cfg["culture"]);
      } catch (Exception e) { Log("config read failed, using defaults: " + e.Message); }
      Native.SetProcessDPIAware();
      Application.EnableVisualStyles();
      InitFonts();
      clockSize = MeasureClock();
      Log("started: font " + timeFont.Name + ", clock " + clockSize.Width + "x" + clockSize.Height + ", time '" + timeFormat + "', date '" + dateFormat + "' (" + culture.Name + ")");

      ui = new Control(); ui.CreateControl();
      Reload("start");

      // colors.json changed (wallpaper-sync). The event is manual-reset and stays set briefly, so wait once and re-arm later.
      var colorsEvent = new EventWaitHandle(false, EventResetMode.ManualReset, @"Local\arch-like-windows-colors-changed");
      WaitOrTimerCallback onColors = null;
      onColors = (s, t) => {
        try { ui.BeginInvoke((Action)(() => Reload("colors"))); } catch { }
        ThreadPool.QueueUserWorkItem(_ => { Thread.Sleep(1500); ThreadPool.RegisterWaitForSingleObject(colorsEvent, onColors, null, -1, true); });
      };
      ThreadPool.RegisterWaitForSingleObject(colorsEvent, onColors, null, -1, true);
      var stopEvent = new EventWaitHandle(false, EventResetMode.ManualReset, @"Local\arch-like-windows-wallpaper-clock-stop");
      ThreadPool.RegisterWaitForSingleObject(stopEvent, (s, t) => { try { ui.BeginInvoke((Action)(() => { Log("stopped"); Application.Exit(); })); } catch { } }, null, -1, true);
      Microsoft.Win32.SystemEvents.DisplaySettingsChanged += (s, e) => { foreach (var w in windows) { w.Close(); w.Dispose(); } windows.Clear(); Reload("display"); };

      var frames = new Thread(FrameLoop) { IsBackground = true, Name = "arch-like-windows-clock-frames" };
      frames.Start();
      // once a second: full-screen check; every 5 s: has the wallpaper changed without wallpaper-sync?
      int ticks = 0;
      var timer = new System.Windows.Forms.Timer { Interval = 1000 };
      timer.Tick += (s, e) => {
        bool fs = ForegroundIsFullscreen();
        if (fs != paused) { paused = fs; Log(fs ? "paused (full screen)" : "resumed"); }
        if (++ticks % 5 == 0) {
          string walls = ApiWallpapers();
          if (walls != lastApiWalls) Reload("wallpaper");
        }
      };
      timer.Start();
      Application.Run();
      foreach (var w in windows) { w.Close(); w.Dispose(); }
    }

    static string ApiWallpapers() {
      try { var sb = new System.Text.StringBuilder(); foreach (var m in Wallpaper.GetMonitors()) sb.Append(m.Wallpaper).Append('|'); return sb.ToString(); }
      catch { return lastApiWalls; }
    }

    static void FrameLoop() {
      while (true) {
        if (paused && !animating) { Thread.Sleep(200); continue; }
        if (Native.DwmFlush() != 0) Thread.Sleep(5);   // wait for the next screen refresh
        int msNow = DateTime.Now.Millisecond;
        if (!animating && msNow >= 50 && msNow < ColonHoldMs) continue;   // nothing changes while the colon is held
        if (Interlocked.Exchange(ref framePending, 1) == 0) {
          try { ui.BeginInvoke((Action)OnFrame); } catch { framePending = 0; Thread.Sleep(100); }
        }
      }
    }

    static void OnFrame() {
      Interlocked.Exchange(ref framePending, 0);
      bool moving = false;
      foreach (var w in windows) { w.StepMove(); moving |= w.Moving; }
      animating = moving;
      if (paused) return;
      var now = DateTime.Now;
      string m = now.ToString("yyyyMMddHHmm");
      if (m != lastMinute) { lastMinute = m; RenderAll(); foreach (var w in windows) moving |= w.Moving; animating = moving; }
      double ms = now.Millisecond + (now.Ticks % 10000) / 10000.0;
      double k = 1.0;
      if (ms >= ColonHoldMs) k = (1 + Math.Cos(2 * Math.PI * (ms - ColonHoldMs) / (1000.0 - ColonHoldMs))) / 2;
      byte a = (byte)Math.Round(k * 255);
      foreach (var w in windows) w.SetColonAlpha(a);
    }

    // Adwaita Sans static instances (Bold for the time, Regular for the date) from the user or system font folder;
    // loaded from the files so they work before signing in again. Otherwise an installed "Adwaita Sans", then Segoe UI.
    static void InitFonts() {
      string[] dirs = {
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Microsoft\Windows\Fonts"),
        Environment.GetFolderPath(Environment.SpecialFolder.Fonts)
      };
      FontFamily regular = null, bold = null;
      foreach (var d in dirs) {
        if (regular == null) regular = LoadFamily(regularFonts, Path.Combine(d, "AdwaitaSans-Regular-static.ttf"));
        if (bold == null) bold = LoadFamily(boldFonts, Path.Combine(d, "AdwaitaSans-Bold-static.ttf"));
      }
      if (regular == null) regular = PickFamily("Adwaita Sans Text", "Adwaita Sans", "Segoe UI");
      if (bold == null) bold = regular;
      timeFont = new Font(bold, 144, bold.IsStyleAvailable(FontStyle.Bold) ? FontStyle.Bold : FontStyle.Regular, GraphicsUnit.Pixel);
      dateFont = new Font(regular, 36, FontStyle.Regular, GraphicsUnit.Pixel);
    }

    static FontFamily LoadFamily(System.Drawing.Text.PrivateFontCollection pfc, string path) {
      if (!File.Exists(path)) return null;
      try { pfc.AddFontFile(path); return pfc.Families.Length > 0 ? pfc.Families[pfc.Families.Length - 1] : null; }
      catch (Exception e) { Log("font load failed " + path + ": " + e.Message); return null; }
    }

    static FontFamily PickFamily(params string[] names) {
      foreach (var n in names) { try { return new FontFamily(n); } catch (ArgumentException) { } }
      return FontFamily.GenericSansSerif;
    }

    static Size MeasureClock() {
      var sample = new DateTime(2026, 12, 30, 20, 58, 0);
      Rectangle r;
      using (var b = Compose(sample.ToString(timeFormat, culture), sample.ToString(dateFormat, culture), 0, out r)) return b.Size;
    }

    static bool ForegroundIsFullscreen() {
      IntPtr fg = Native.GetForegroundWindow(); if (fg == IntPtr.Zero) return false;
      var sb = new System.Text.StringBuilder(64); Native.GetClassName(fg, sb, 64);
      string cls = sb.ToString(); if (cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd") return false;
      Native.RECT r; if (!Native.GetWindowRect(fg, out r)) return false;
      foreach (var s in Screen.AllScreens) {
        var b = s.Bounds;
        if (r.Left <= b.Left && r.Top <= b.Top && r.Right >= b.Right && r.Bottom >= b.Bottom) return true;
      }
      return false;
    }

    // Colors and wallpapers. With wallpaper-sync, colors.json names the picture that is fading in (so the clock moves
    // with the fade); otherwise the clock asks Windows for each monitor's wallpaper and derives colors from the accent.
    static void Reload(string why) {
      lastApiWalls = ApiWallpapers();
      var mons = new List<Tuple<Rectangle, string>>();
      try { foreach (var m in Wallpaper.GetMonitors()) mons.Add(Tuple.Create(new Rectangle(m.Left, m.Top, m.Width, m.Height), m.Wallpaper)); }
      catch (Exception e) { Log("monitors from Windows failed: " + e.Message); }
      if (mons.Count == 0) foreach (var s in Screen.AllScreens) mons.Add(Tuple.Create(s.Bounds, ""));

      Dictionary<string, object> doc = null;
      for (int i = 0; i < 5 && doc == null && File.Exists(colorsPath); i++) {
        try { doc = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(File.ReadAllText(colorsPath)); }
        catch (Exception) { Thread.Sleep(200); }   // being replaced
      }
      if (doc != null && doc.ContainsKey("colors")) {
        var c = doc["colors"] as Dictionary<string, object>;
        if (c != null && c.ContainsKey("primary")) primary = (string)c["primary"];
        if (c != null && c.ContainsKey("on_surface")) onSurface = (string)c["on_surface"];
        colorsSource = "colors.json " + (doc.ContainsKey("source") ? doc["source"] : "");
        string next = doc.ContainsKey("wallpaper") ? doc["wallpaper"] as string : null;
        DateTime updated;
        bool fresh = doc.ContainsKey("updated") && DateTime.TryParse((string)doc["updated"], null, System.Globalization.DateTimeStyles.RoundtripKind, out updated) && (DateTime.Now - updated.ToLocalTime()).TotalSeconds < 30;
        if (!string.IsNullOrEmpty(next) && fresh) for (int i = 0; i < mons.Count; i++) mons[i] = Tuple.Create(mons[i].Item1, next);
      } else {
        try {
          var p = (byte[])Microsoft.Win32.Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent", "AccentPalette", null);
          if (p != null && p.Length >= 16) {
            var pal = Palette.FromSeed(p[12], p[13], p[14]);
            primary = pal["primary"]; onSurface = pal["on_surface"]; colorsSource = "accent";
          }
        } catch (Exception e) { Log("accent read failed: " + e.Message); }
      }

      var keys = new HashSet<string>(); foreach (var m in mons) keys.Add(m.Item1.Left + "," + m.Item1.Top);
      for (int i = windows.Count - 1; i >= 0; i--) if (!keys.Contains(windows[i].MonitorKey)) { windows[i].Close(); windows[i].Dispose(); windows.RemoveAt(i); }
      foreach (var m in mons) {
        string key = m.Item1.Left + "," + m.Item1.Top;
        var w = windows.Find(x => x.MonitorKey == key);
        if (w == null) { w = new ClockWindow { MonitorKey = key }; w.ShowBoth(); windows.Add(w); w.Wallpaper = null; }
        w.Area = m.Item1;
        if (w.Wallpaper != m.Item2) { w.NeedsFade = w.Wallpaper != null; w.Wallpaper = m.Item2; PickPosition(w); }
      }
      Log("reload (" + why + "): " + mons.Count + " monitor(s), colors " + colorsSource + " primary=" + primary);
      RenderAll();
    }

    static void PickPosition(ClockWindow w) {
      var p = ClockPlacer.Pick(w.Wallpaper, w.Area.Width, w.Area.Height, clockSize.Width, clockSize.Height, positionsPath, cachePath);
      w.PctX = p.X; w.PctY = p.Y; w.NoPosition = false;
      Log("monitor " + w.MonitorKey + " " + w.Area.Width + "x" + w.Area.Height + ": " + Path.GetFileName(w.Wallpaper) + " -> x=" + p.X + "% y=" + p.Y + "% (" + p.Source + (p.Note != "" ? ", " + p.Note : "") + ")");
    }

    static void RenderAll() {
      var now = DateTime.Now;
      string t = now.ToString(timeFormat, culture), d = now.ToString(dateFormat, culture);
      foreach (var w in windows) {
        if (w.NoPosition) { w.HideBoth(); continue; }
        if (!w.Visible) w.ShowBoth();
        try { Render(w, t, d); } catch (Exception e) { Log("render failed: " + e.Message); }
      }
    }

    static Color Hex(string h, Color fallback) {
      try { return ColorTranslator.FromHtml(h); } catch { return fallback; }
    }

    // Text is drawn as paths (smooth edges, correct alpha). The shadow is blurred black behind it.
    static void Render(ClockWindow w, string t, string d) {
      Rectangle region;
      var bmp = Compose(t, d, 1, out region);       // body without the colon (owned by the window, disposed on the next image)
      Bitmap colon;
      using (var full = Compose(t, d, 2, out region)) {   // only the colon and its shadow
        if (region.Width <= 0) region = new Rectangle(0, 0, 1, 1);
        colon = full.Clone(region, PixelFormat.Format32bppPArgb);
      }
      int W = bmp.Width, H = bmp.Height;
      // centre at (width * x%, height * y%), kept inside the monitor
      int x = w.Area.Left + Clamp((int)Math.Round(w.Area.Width * w.PctX / 100 - W / 2.0), 0, w.Area.Width - W);
      int y = w.Area.Top + Clamp((int)Math.Round(w.Area.Height * w.PctY / 100 - H / 2.0), 0, w.Area.Height - H);
      w.SetImage(bmp, colon, region.Location, x, y, w.NeedsFade && !paused);
      w.NeedsFade = false;
    }

    // mode: 0 = everything, 1 = without the colon (body), 2 = only the colon and its shadow (small blinking window)
    // colonRegion: where the colon and its shadow are
    static Bitmap Compose(string t, string d, int mode, out Rectangle colonRegion) {
      colonRegion = Rectangle.Empty;
      // time in primary, date in on_surface, black shadow (about 0.5 opacity)
      Color timeColor = Hex(primary, Color.White);
      Color dateColor = Hex(onSurface, Color.FromArgb(230, 230, 230));

      var fmt = StringFormat.GenericTypographic;
      // Winding fill so glyphs with overlapping contours (static instances of variable fonts) are not punched out
      var pt = new GraphicsPath(FillMode.Winding); pt.AddString(t, timeFont.FontFamily, (int)timeFont.Style, timeFont.Size, new PointF(0, 0), fmt);
      var pd = new GraphicsPath(FillMode.Winding); pd.AddString(d, dateFont.FontFamily, (int)dateFont.Style, dateFont.Size, new PointF(0, 0), fmt);
      RectangleF bt = pt.GetBounds(), bd = pd.GetBounds();
      // gap between time and date (about one line of the original Qt layout)
      float gap = 44, contentW = Math.Max(bt.Width, bd.Width), contentH = bt.Height + gap + bd.Height;
      int W = (int)Math.Ceiling(contentW) + Pad * 2, H = (int)Math.Ceiling(contentH) + Pad * 2;
      float offX = Pad + (contentW - bt.Width) / 2 - bt.X;
      using (var mt = new Matrix()) { mt.Translate(offX, Pad - bt.Y); pt.Transform(mt); }
      // horizontal range of the colon: from the right edge of the text before it to the right edge including it
      RectangleF? colonCut = null;
      int ci = t.IndexOf(':');
      if (ci > 0) {
        using (var a = new GraphicsPath(FillMode.Winding)) using (var b = new GraphicsPath(FillMode.Winding)) {
          a.AddString(t.Substring(0, ci), timeFont.FontFamily, (int)timeFont.Style, timeFont.Size, new PointF(0, 0), fmt);
          b.AddString(t.Substring(0, ci + 1), timeFont.FontFamily, (int)timeFont.Style, timeFont.Size, new PointF(0, 0), fmt);
          float x0 = a.GetBounds().Right + offX + 1, x1 = b.GetBounds().Right + offX + 1;
          var cutRect = new RectangleF(x0, 0, Math.Max(0, x1 - x0), 100000);
          if (mode != 0) colonCut = cutRect;
          int margin = ShadowRadius * 3 + 2;   // room for the blurred shadow
          colonRegion = Rectangle.FromLTRB((int)Math.Floor(x0) - margin, 0, (int)Math.Ceiling(x1) + margin, H);
        }
      }
      using (var md = new Matrix()) { md.Translate(Pad + (contentW - bd.Width) / 2 - bd.X, Pad + bt.Height + gap - bd.Y); pd.Transform(md); }

      var bmp = new Bitmap(W, H, PixelFormat.Format32bppPArgb);
      using (var g = Graphics.FromImage(bmp)) {
        g.Clear(Color.Transparent);
        // shadow: glyph shapes in black, alpha blurred, laid behind at reduced opacity
        using (var shadow = BlurredShadow(W, H, pt, pd, 2, ShadowRadius, ShadowOpacity, colonCut, mode == 2)) g.DrawImage(shadow, 0, 0);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.PixelOffsetMode = PixelOffsetMode.HighQuality;
        if (colonCut.HasValue) g.SetClip(colonCut.Value, mode == 2 ? CombineMode.Replace : CombineMode.Exclude);
        using (var b = new SolidBrush(timeColor)) g.FillPath(b, pt);
        g.ResetClip();
        if (mode != 2) using (var b = new SolidBrush(dateColor)) g.FillPath(b, pd);
      }
      pt.Dispose(); pd.Dispose();
      return bmp;
    }


    const int ShadowRadius = 2;                          // blur radius (three box blurs ~ Gaussian, sigma about 2px)
    const double ShadowOpacity = 0.5;

    // Takes the alpha of the glyph shapes, blurs it and returns a black shadow image
    // cut: the colon range. onlyCut: only the colon shadow; otherwise everything but the colon
    static Bitmap BlurredShadow(int W, int H, GraphicsPath pt, GraphicsPath pd, float dy, int r, double opacity, RectangleF? cut, bool onlyCut) {
      var a = new byte[W * H];
      using (var mask = new Bitmap(W, H, PixelFormat.Format32bppArgb))
      using (var gm = Graphics.FromImage(mask)) {
        gm.Clear(Color.Transparent); gm.SmoothingMode = SmoothingMode.AntiAlias;
        if (cut.HasValue) gm.SetClip(cut.Value, onlyCut ? CombineMode.Replace : CombineMode.Exclude);
        gm.TranslateTransform(0, dy);
        using (var b = new SolidBrush(Color.White)) { gm.FillPath(b, pt); gm.ResetClip(); if (!onlyCut) gm.FillPath(b, pd); }
        var data = mask.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        var px = new byte[data.Stride * H]; Marshal.Copy(data.Scan0, px, 0, px.Length); mask.UnlockBits(data);
        for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) a[y * W + x] = px[y * data.Stride + x * 4 + 3];
      }
      var tmp = new byte[W * H];
      for (int pass = 0; pass < 3; pass++) { BoxBlur(a, tmp, W, H, r, true); BoxBlur(tmp, a, W, H, r, false); }
      var outBmp = new Bitmap(W, H, PixelFormat.Format32bppPArgb);
      var od = outBmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.WriteOnly, PixelFormat.Format32bppPArgb);
      var o = new byte[od.Stride * H];
      for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) o[y * od.Stride + x * 4 + 3] = (byte)(a[y * W + x] * opacity);   // black: RGB stays 0
      Marshal.Copy(o, 0, od.Scan0, o.Length); outBmp.UnlockBits(od);
      return outBmp;
    }

    // horizontal or vertical box blur (moving average)
    static void BoxBlur(byte[] src, byte[] dst, int W, int H, int r, bool horizontal) {
      int n = horizontal ? H : W, len = horizontal ? W : H, div = 2 * r + 1;
      for (int i = 0; i < n; i++) {
        int sum = 0;
        for (int k = -r; k <= r; k++) sum += Get(src, W, i, Math.Max(0, Math.Min(len - 1, k)), horizontal);
        for (int j = 0; j < len; j++) {
          Set(dst, W, i, j, horizontal, (byte)(sum / div));
          sum += Get(src, W, i, Math.Min(len - 1, j + r + 1), horizontal) - Get(src, W, i, Math.Max(0, j - r), horizontal);
        }
      }
    }
    static int Get(byte[] a, int W, int i, int j, bool h) { return h ? a[i * W + j] : a[j * W + i]; }
    static void Set(byte[] a, int W, int i, int j, bool h, byte v) { if (h) a[i * W + j] = v; else a[j * W + i] = v; }

    static int Clamp(int v, int lo, int hi) { return Math.Max(lo, Math.Min(hi, v)); }
  }
}
