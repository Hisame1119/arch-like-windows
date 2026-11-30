// arch-like-windows: a dark Material You style palette from one seed color, without matugen.
// It follows the "tonal-spot" scheme roles: each role is a tone (CIELAB L*) of a palette that shares the seed hue
// (tertiary is rotated by 60 degrees). Chroma is reduced until the color fits sRGB.
// Compared with matugen 4.2 (scheme-tonal-spot, dark) on 8 seeds, the average difference is about 1-6 delta E.
using System;
using System.Collections.Generic;

namespace ArchLike {
  public static class Palette {
    // role -> palette (p primary, s secondary, t tertiary, n neutral, v neutral variant) and tone
    static readonly string[] Roles = {
      "primary:p:80", "on_primary:p:20", "primary_container:p:30", "on_primary_container:p:90",
      "secondary:s:80", "tertiary:t:80",
      "surface:n:6", "surface_container_low:n:10", "surface_container:n:12", "surface_container_high:n:17", "surface_container_highest:n:22",
      "on_surface:n:90", "on_surface_variant:v:80", "outline:v:60", "outline_variant:v:30"
    };
    public static readonly string[] Names = {
      "primary", "on_primary", "primary_container", "on_primary_container", "secondary", "tertiary",
      "surface", "surface_container_low", "surface_container", "surface_container_high", "surface_container_highest",
      "on_surface", "on_surface_variant", "outline", "outline_variant", "error"
    };

    public static Dictionary<string, string> FromSeed(int r, int g, int b) {
      double L, C, h; RgbToLch(r, g, b, out L, out C, out h);
      var res = new Dictionary<string, string>();
      foreach (var spec in Roles) {
        var p = spec.Split(':');
        double chroma = p[1] == "p" ? 40 : p[1] == "s" ? 16 : p[1] == "t" ? 26 : p[1] == "n" ? 5 : 9;
        double hue = p[1] == "t" ? (h + 60) % 360 : h;
        res[p[0]] = LchToHex(double.Parse(p[2]), chroma, hue);
      }
      res["error"] = "#ffb4ab";
      return res;
    }

    public static Dictionary<string, string> FromHex(string hex) {
      int[] c = ParseHex(hex);
      return FromSeed(c[0], c[1], c[2]);
    }

    public static int[] ParseHex(string hex) {
      hex = hex.TrimStart('#');
      return new[] { Convert.ToInt32(hex.Substring(0, 2), 16), Convert.ToInt32(hex.Substring(2, 2), 16), Convert.ToInt32(hex.Substring(4, 2), 16) };
    }

    // WCAG contrast ratio of two "#rrggbb" colors (1..21)
    public static double Contrast(string a, string b) {
      double la = Luminance(ParseHex(a)), lb = Luminance(ParseHex(b));
      return (Math.Max(la, lb) + 0.05) / (Math.Min(la, lb) + 0.05);
    }

    static double ToLinear(double c) { c /= 255.0; return c <= 0.04045 ? c / 12.92 : Math.Pow((c + 0.055) / 1.055, 2.4); }
    static double FromLinear(double c) { c = c <= 0.0031308 ? 12.92 * c : 1.055 * Math.Pow(c, 1 / 2.4) - 0.055; return c * 255.0; }
    static double Luminance(int[] c) { return 0.2126 * ToLinear(c[0]) + 0.7152 * ToLinear(c[1]) + 0.0722 * ToLinear(c[2]); }

    const double Xn = 0.95047, Yn = 1.0, Zn = 1.08883;
    static double F(double t) { return t > 216.0 / 24389 ? Math.Pow(t, 1.0 / 3) : (24389.0 / 27 * t + 16) / 116; }
    static double Fi(double t) { double t3 = t * t * t; return t3 > 216.0 / 24389 ? t3 : (116 * t - 16) / (24389.0 / 27); }

    public static void RgbToLch(int r, int g, int b, out double L, out double C, out double h) {
      double R = ToLinear(r), G = ToLinear(g), B = ToLinear(b);
      double x = 0.4124 * R + 0.3576 * G + 0.1805 * B, y = 0.2126 * R + 0.7152 * G + 0.0722 * B, z = 0.0193 * R + 0.1192 * G + 0.9505 * B;
      double fx = F(x / Xn), fy = F(y / Yn), fz = F(z / Zn);
      L = 116 * fy - 16;
      double a = 500 * (fx - fy), bb = 200 * (fy - fz);
      C = Math.Sqrt(a * a + bb * bb);
      h = (Math.Atan2(bb, a) * 180 / Math.PI + 360) % 360;
    }

    static bool LchToLinear(double L, double C, double h, double[] lin) {
      double a = C * Math.Cos(h * Math.PI / 180), b = C * Math.Sin(h * Math.PI / 180);
      double fy = (L + 16) / 116, fx = fy + a / 500, fz = fy - b / 200;
      double x = Xn * Fi(fx), y = Yn * Fi(fy), z = Zn * Fi(fz);
      lin[0] = 3.2406 * x - 1.5372 * y - 0.4986 * z;
      lin[1] = -0.9689 * x + 1.8758 * y + 0.0415 * z;
      lin[2] = 0.0557 * x - 0.2040 * y + 1.0570 * z;
      const double e = 1e-9;
      return lin[0] >= -e && lin[0] <= 1 + e && lin[1] >= -e && lin[1] <= 1 + e && lin[2] >= -e && lin[2] <= 1 + e;
    }

    public static string LchToHex(double L, double C, double h) {
      var lin = new double[3];
      if (!LchToLinear(L, C, h, lin)) {
        double lo = 0, hi = C;   // reduce chroma until the color is inside sRGB
        for (int i = 0; i < 25; i++) { double mid = (lo + hi) / 2; if (LchToLinear(L, mid, h, lin)) lo = mid; else hi = mid; }
        LchToLinear(L, lo, h, lin);
      }
      int[] o = new int[3];
      for (int i = 0; i < 3; i++) o[i] = (int)Math.Round(Math.Max(0, Math.Min(255, FromLinear(Math.Max(0, Math.Min(1, lin[i]))))));
      return string.Format("#{0:x2}{1:x2}{2:x2}", o[0], o[1], o[2]);
    }
  }
}
