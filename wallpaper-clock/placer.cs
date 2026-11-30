// arch-like-windows: where to put the clock on a wallpaper.
// Order: 1. a position you set by hand in positions.json  2. the cache  3. the quietest area of the picture  4. top right.
// "Quietest" = the clock-sized area with the least detail: the picture is cropped like Windows "Fill", scaled down,
// and for every candidate area the average brightness gradient is measured. The top bar and the taskbar are avoided.
// No face detection, no Python: plain System.Drawing.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Web.Script.Serialization;

namespace ArchLike {
  public class Placement {
    public double X, Y;          // centre of the clock in % of the monitor
    public string Source = "";   // manual / cache / computed / default
    public string Note = "";
  }

  public static class ClockPlacer {
    public static int TopReserve = 48;      // status bar
    public static int BottomReserve = 56;   // taskbar
    public const double DefaultX = 80, DefaultY = 22;
    const int Scale = 8;                     // analyse at 1/8 of the monitor size

    // positions.json: { "wallpapers": { "<file name>": { "x": 25, "y": 30 } or { "1920x1080": { "x": .., "y": .. } } } }
    public static Placement Pick(string wallpaper, int monW, int monH, int clockW, int clockH, string positionsPath, string cachePath) {
      var p = FromManual(wallpaper, monW, monH, positionsPath);
      if (p != null) return p;
      string key = CacheKey(wallpaper, monW, monH, clockW, clockH);
      var cache = ReadJson(cachePath);
      if (key != null && cache.ContainsKey(key)) {
        var c = cache[key] as Dictionary<string, object>;
        if (c != null) return new Placement { X = Convert.ToDouble(c["x"]), Y = Convert.ToDouble(c["y"]), Source = "cache" };
      }
      try {
        p = Compute(wallpaper, monW, monH, clockW, clockH);
      } catch (Exception e) {
        return new Placement { X = DefaultX, Y = DefaultY, Source = "default", Note = e.GetType().Name + ": " + e.Message };
      }
      if (key != null) {
        cache[key] = new Dictionary<string, object> { { "x", p.X }, { "y", p.Y } };
        try { WriteJson(cachePath, cache); } catch (Exception e) { p.Note = "cache write failed: " + e.Message; }
      }
      return p;
    }

    static string CacheKey(string wallpaper, int w, int h, int cw, int ch) {
      if (string.IsNullOrEmpty(wallpaper) || !File.Exists(wallpaper)) return null;
      return string.Format(CultureInfo.InvariantCulture, "{0}|{1}|{2}x{3}|{4}x{5}|{6}x{7}", wallpaper.ToLowerInvariant(),
        File.GetLastWriteTimeUtc(wallpaper).Ticks, w, h, cw, ch, TopReserve, BottomReserve);
    }

    static Placement FromManual(string wallpaper, int w, int h, string path) {
      if (string.IsNullOrEmpty(wallpaper)) return null;
      var root = ReadJson(path);
      if (!root.ContainsKey("wallpapers")) return null;
      var wps = root["wallpapers"] as Dictionary<string, object>;
      if (wps == null) return null;
      string name = Path.GetFileName(wallpaper);
      foreach (var kv in wps) {
        if (!string.Equals(kv.Key, name, StringComparison.OrdinalIgnoreCase)) continue;
        var e = kv.Value as Dictionary<string, object>;
        if (e == null) return null;
        string size = w + "x" + h;
        if (e.ContainsKey(size)) e = e[size] as Dictionary<string, object>;
        if (e != null && e.ContainsKey("x") && e.ContainsKey("y"))
          return new Placement { X = Convert.ToDouble(e["x"]), Y = Convert.ToDouble(e["y"]), Source = "manual" };
      }
      return null;
    }

    // Crops like "Fill", scales to 1/Scale, measures detail per clock-sized area, returns the quietest one.
    public static Placement Compute(string wallpaper, int monW, int monH, int clockW, int clockH) {
      int w = Math.Max(8, monW / Scale), h = Math.Max(8, monH / Scale);
      float[] lum = new float[w * h];
      using (var src = Image.FromFile(wallpaper)) using (var small = new Bitmap(w, h, PixelFormat.Format32bppArgb)) {
        double s = Math.Max((double)monW / src.Width, (double)monH / src.Height);
        double sw = monW / s, sh = monH / s;
        var crop = new RectangleF((float)((src.Width - sw) / 2), (float)((src.Height - sh) / 2), (float)sw, (float)sh);
        using (var g = Graphics.FromImage(small)) {
          g.InterpolationMode = InterpolationMode.HighQualityBilinear;
          g.DrawImage(src, new Rectangle(0, 0, w, h), crop, GraphicsUnit.Pixel);
        }
        var data = small.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        var px = new byte[data.Stride * h];
        Marshal.Copy(data.Scan0, px, 0, px.Length);
        small.UnlockBits(data);
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
          int i = y * data.Stride + x * 4;
          lum[y * w + x] = 0.0722f * px[i] + 0.7152f * px[i + 1] + 0.2126f * px[i + 2];
        }
      }
      // gradient magnitude, then an integral image so any rectangle's sum is O(1)
      var sum = new double[(w + 1) * (h + 1)];
      for (int y = 0; y < h; y++) {
        double row = 0;
        for (int x = 0; x < w; x++) {
          float c = lum[y * w + x];
          float gx = x + 1 < w ? Math.Abs(lum[y * w + x + 1] - c) : 0;
          float gy = y + 1 < h ? Math.Abs(lum[(y + 1) * w + x] - c) : 0;
          row += gx + gy;
          sum[(y + 1) * (w + 1) + x + 1] = sum[y * (w + 1) + x + 1] + row;
        }
      }
      int cw = Math.Max(1, (int)Math.Ceiling((double)clockW / Scale)), ch = Math.Max(1, (int)Math.Ceiling((double)clockH / Scale));
      int top = (int)Math.Ceiling((double)TopReserve / Scale), bottom = h - (int)Math.Ceiling((double)BottomReserve / Scale);
      int margin = Math.Max(1, 16 / Scale);
      double best = double.MaxValue; int bx = -1, by = -1;
      for (int y = top + margin; y + ch <= bottom - margin; y++) {
        for (int x = margin; x + cw <= w - margin; x++) {
          double v = sum[(y + ch) * (w + 1) + x + cw] - sum[y * (w + 1) + x + cw] - sum[(y + ch) * (w + 1) + x] + sum[y * (w + 1) + x];
          // on a tie (e.g. a plain picture) prefer the area closest to the default spot
          double dx = (x + cw / 2.0) / w * 100 - DefaultX, dy = (y + ch / 2.0) / h * 100 - DefaultY;
          v += (dx * dx + dy * dy) * 1e-6;
          if (v < best) { best = v; bx = x; by = y; }
        }
      }
      if (bx < 0) return new Placement { X = DefaultX, Y = DefaultY, Source = "default", Note = "clock larger than the free area" };
      return new Placement {
        X = Math.Round((bx + cw / 2.0) / w * 100, 1), Y = Math.Round((by + ch / 2.0) / h * 100, 1), Source = "computed",
        Note = string.Format(CultureInfo.InvariantCulture, "detail {0:0.0}", best / (cw * ch))
      };
    }

    static Dictionary<string, object> ReadJson(string path) {
      try {
        if (!string.IsNullOrEmpty(path) && File.Exists(path)) {
          var d = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(File.ReadAllText(path));
          if (d != null) return d;
        }
      } catch { }
      return new Dictionary<string, object>();
    }

    static void WriteJson(string path, Dictionary<string, object> d) {
      Directory.CreateDirectory(Path.GetDirectoryName(path));
      string tmp = path + ".tmp";
      File.WriteAllText(tmp, new JavaScriptSerializer().Serialize(d));
      if (File.Exists(path)) File.Delete(path);
      File.Move(tmp, path);
    }
  }
}
