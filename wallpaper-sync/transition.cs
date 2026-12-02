// arch-like-windows: smooth wallpaper changes. The wallpaper API has no animation, so:
//   1. show the current picture (same "Fill" crop) as a click-through window just above the desktop (below the taskbar) on every monitor
//   2. change the wallpaper underneath and wait a fixed time until Windows has repainted it (it takes 1-2 s)
//   3. fade the overlay out (cross-fade)
// The overlay is an ordinary window, so screen recorders see the fade too (it is not excluded from capture on purpose).
// The crop of the new picture is kept for the next change, so only one image is decoded per change.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace ArchLike {
  class OverlayWindow : Form {
    public OverlayWindow() { FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; StartPosition = FormStartPosition.Manual; Text = "arch-like-windows-transition"; }
    protected override CreateParams CreateParams {
      get { var cp = base.CreateParams; cp.ExStyle |= 0x80000 | 0x20 | 0x80 | 0x8000000; return cp; }   // LAYERED | TRANSPARENT | TOOLWINDOW | NOACTIVATE
    }
    protected override bool ShowWithoutActivation { get { return true; } }

    [StructLayout(LayoutKind.Sequential)] struct POINT { public int x, y; }
    [StructLayout(LayoutKind.Sequential)] struct SIZE { public int cx, cy; }
    [StructLayout(LayoutKind.Sequential, Pack = 1)] struct BLEND { public byte Op, Flags, Alpha, Format; }
    [DllImport("user32.dll")] static extern bool UpdateLayeredWindow(IntPtr h, IntPtr dst, ref POINT p, ref SIZE s, IntPtr src, ref POINT sp, int key, ref BLEND b, int f);
    [DllImport("user32.dll")] static extern bool UpdateLayeredWindow(IntPtr h, IntPtr dst, IntPtr p, IntPtr s, IntPtr src, IntPtr sp, int key, ref BLEND b, int f);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
    [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc, IntPtr o);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);

    // Just above the desktop (Progman) and below the taskbar (HWND_BOTTOM can end up above the taskbar)
    public void PlaceAboveDesktop() {
      IntPtr progman = FindWindow("Progman", null);
      IntPtr above = progman == IntPtr.Zero ? IntPtr.Zero : GetWindow(progman, 3 /* GW_HWNDPREV */);
      if (above == Handle) return;
      SetWindowPos(Handle, above == IntPtr.Zero ? new IntPtr(1) : above, 0, 0, 0, 0, 0x1 | 0x2 | 0x10);
    }
    // Puts rows top..top+height of the picture at the same place on the monitor (once)
    public void Put(Bitmap bmp, int x, int y, int top, int height) {
      IntPtr sdc = GetDC(IntPtr.Zero), mdc = CreateCompatibleDC(sdc);
      IntPtr hb = bmp.GetHbitmap(Color.FromArgb(0)), old = SelectObject(mdc, hb);
      try {
        var size = new SIZE { cx = bmp.Width, cy = height }; var sp = new POINT { y = top }; var dp = new POINT { x = x, y = y + top };
        var b = new BLEND { Alpha = 255, Format = 1 };
        // move it down to the desktop before drawing; otherwise the picture flashes in front of other windows for a few frames
        PlaceAboveDesktop();
        UpdateLayeredWindow(Handle, sdc, ref dp, ref size, mdc, ref sp, 0, ref b, 2);
        PlaceAboveDesktop();
      } finally { SelectObject(mdc, old); DeleteObject(hb); DeleteDC(mdc); ReleaseDC(IntPtr.Zero, sdc); }
    }
    // Changes only the opacity (the picture is not sent again)
    public void SetAlpha(byte a) {
      var b = new BLEND { Alpha = a, Format = 1 };
      UpdateLayeredWindow(Handle, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, 0, ref b, 2);
    }
  }

  public static class Transition {
    static Bitmap cached; static string cachedKey;
    const int RepaintWaitMs = 3000;   // repaint took 1.2-2.3 s in logs; keep a margin
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();

    // Same crop as Windows "Fill": scale until the screen is covered, keep the aspect ratio, cut out the centre
    static Bitmap Fill(string path, int w, int h) {
      using (var src = Image.FromFile(path)) {
        double s = Math.Max((double)w / src.Width, (double)h / src.Height);
        double sw = w / s, sh = h / s;
        var r = new RectangleF((float)((src.Width - sw) / 2), (float)((src.Height - sh) / 2), (float)sw, (float)sh);
        var bmp = new Bitmap(w, h, PixelFormat.Format32bppPArgb);
        using (var g = Graphics.FromImage(bmp)) {
          g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
          g.DrawImage(src, new Rectangle(0, 0, w, h), r, GraphicsUnit.Pixel);
        }
        return bmp;
      }
    }

    static Bitmap Get(string path, int w, int h) {
      string key = path + "|" + w + "x" + h + "|" + File.GetLastWriteTimeUtc(path).Ticks;
      if (cachedKey != key) { if (cached != null) cached.Dispose(); cached = Fill(path, w, h); cachedKey = key; }
      return cached;
    }

    static void Pump(int ms) {
      var sw = Stopwatch.StartNew();
      do { Application.DoEvents(); Thread.Sleep(10); } while (sw.ElapsedMilliseconds < ms);
    }

    // Changes from oldPath to newPath. Without a readable oldPath it just switches. Returns a note for the log.
    public static string Crossfade(string oldPath, string newPath, int fadeMs) { return Crossfade(oldPath, newPath, fadeMs, null); }

    // beforeFade runs right before the fade starts (so colors change first). Its exceptions are noted and ignored.
    public static string Crossfade(string oldPath, string newPath, int fadeMs, Action beforeFade) {
      SetProcessDPIAware();   // screen coordinates in physical pixels
      var forms = new List<OverlayWindow>();
      string note = "";
      try {
        var mons = Wallpaper.GetMonitors();
        if (!string.IsNullOrEmpty(oldPath) && File.Exists(oldPath)) {
          foreach (var m in mons) {
            // One window covering the whole monitor counts as a full-screen app and Windows hides the taskbar.
            // So use two: the body, 1px shorter, and a strip for the last row (else that row shows the new picture early).
            var bmp = Get(oldPath, m.Width, m.Height);
            int body = Math.Max(1, m.Height - 1);
            var f = new OverlayWindow(); f.Show(); f.Put(bmp, m.Left, m.Top, 0, body); forms.Add(f);
            if (m.Height > 1) { var g = new OverlayWindow(); g.Show(); g.Put(bmp, m.Left, m.Top, body, m.Height - body); forms.Add(g); }
          }
          Pump(50);
        } else note = "no previous image; ";

        // Change the wallpaper and wait a fixed time for Windows to repaint it.
        // The overlay is deliberately NOT excluded from capture (WDA_EXCLUDEFROMCAPTURE):
        // doing so disturbed screen recorders. The fade shows up in recordings like any window.
        if (forms.Count == 0) {
          // no previous picture (first run or deleted): switch directly
          Wallpaper.SetAll(newPath);
          if (beforeFade != null) { try { beforeFade(); } catch (Exception e) { note += "beforeFade failed: " + e.Message + "; "; } }
          note += "switched without fade";
          return note;
        }
        Wallpaper.SetAll(newPath);
        Pump(RepaintWaitMs);
        note += "waited " + RepaintWaitMs + "ms";

        // fade out (ease-in-out)
        if (beforeFade != null) { try { beforeFade(); } catch (Exception e) { note += "; beforeFade failed: " + e.Message; } }
        if (forms.Count > 0) {
          var t = Stopwatch.StartNew();
          while (t.ElapsedMilliseconds < fadeMs) {
            double k = (double)t.ElapsedMilliseconds / fadeMs; k = k * k * (3 - 2 * k);
            byte a = (byte)Math.Round(255 * (1 - k));
            foreach (var f in forms) f.SetAlpha(a);
            Application.DoEvents(); Thread.Sleep(8);
          }
        }
      } finally {
        foreach (var f in forms) { try { f.SetAlpha(0); f.Hide(); f.Close(); } catch { } f.Dispose(); }
        Application.DoEvents();
      }
      // prepare the crop of the new picture for the next change
      try { var m0 = Wallpaper.GetMonitors(); if (m0.Length > 0) Get(newPath, m0[0].Width, m0[0].Height); } catch (Exception e) { note += "; cache failed: " + e.Message; }
      return note;
    }
  }
}
