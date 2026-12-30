using System;
using System.Threading.Tasks;
using UnityEngine;

namespace Heirloom.Art
{
    /// <summary>Paints a texture. Everything wraps around the edges, so the result can be tiled.</summary>
    public sealed class Paper
    {
        public readonly int size;
        public readonly Color[] pixels;

        public Paper(int size, Color fill)
        {
            this.size = size;
            pixels = new Color[size * size];
            Array.Fill(pixels, fill);
        }

        public Paper(int size, string fill) : this(size, Blob.Hex(fill)) { }

        public Paper Each(Func<float, float, Color, Color> paint)
        {
            Parallel.For(0, size, y =>
            {
                for (var x = 0; x < size; x++)
                    pixels[y * size + x] = paint((x + .5f) / size, (y + .5f) / size, pixels[y * size + x]);
            });
            return this;
        }

        /// <summary>
        /// Fills the inside of a shape around a point. <paramref name="distance"/> gets the offset from that point and
        /// says how far outside the shape it is.
        /// </summary>
        public Paper Shape(float cx, float cy, float reach, Func<float, float, float> distance, Color color,
            float alpha = 1, float soft = 0)
        {
            var edge = Mathf.Max(soft, 1.2f / size);
            var x0 = Mathf.FloorToInt((cx - reach) * size);
            var x1 = Mathf.CeilToInt((cx + reach) * size);
            var y0 = Mathf.FloorToInt((cy - reach) * size);
            var y1 = Mathf.CeilToInt((cy + reach) * size);
            for (var y = y0; y <= y1; y++)
            for (var x = x0; x <= x1; x++)
            {
                var d = distance((x + .5f) / size - cx, (y + .5f) / size - cy);
                var a = Mathf.Clamp01(.5f - d / edge) * alpha;
                if (a <= 0) continue;
                var i = (y % size + size) % size * size + (x % size + size) % size;
                var c = Color.Lerp(pixels[i], color, a);
                c.a = Mathf.Max(pixels[i].a, a);
                pixels[i] = c;
            }
            return this;
        }

        public Paper Dot(float x, float y, float radius, Color color, float alpha = 1, float soft = 0) =>
            Shape(x, y, radius + soft + 2f / size, (dx, dy) => Mathf.Sqrt(dx * dx + dy * dy) - radius, color, alpha, soft);

        public Paper Oval(float x, float y, float rx, float ry, float degrees, Color color, float alpha = 1, float soft = 0)
        {
            var c = Mathf.Cos(degrees * Mathf.Deg2Rad);
            var s = Mathf.Sin(degrees * Mathf.Deg2Rad);
            return Shape(x, y, Mathf.Max(rx, ry) + soft + 2f / size, (dx, dy) =>
            {
                var u = (dx * c + dy * s) / rx;
                var v = (dy * c - dx * s) / ry;
                return (Mathf.Sqrt(u * u + v * v) - 1) * Mathf.Min(rx, ry);
            }, color, alpha, soft);
        }

        public Paper Line(float x0, float y0, float x1, float y1, float width, Color color, float alpha = 1, float soft = 0)
        {
            var bx = x1 - x0;
            var by = y1 - y0;
            var len = Mathf.Sqrt(bx * bx + by * by);
            return Shape(x0, y0, len + width + soft + 2f / size, (dx, dy) =>
            {
                var t = Mathf.Clamp01((dx * bx + dy * by) / Mathf.Max(len * len, 1e-8f));
                var ex = dx - bx * t;
                var ey = dy - by * t;
                return Mathf.Sqrt(ex * ex + ey * ey) - width * .5f;
            }, color, alpha, soft);
        }

        public Paper RoundRect(float x, float y, float hw, float hh, float round, Color color, float alpha = 1, float soft = 0) =>
            Shape(x, y, Mathf.Max(hw, hh) + soft + 2f / size, (dx, dy) =>
            {
                var qx = Mathf.Abs(dx) - hw + round;
                var qy = Mathf.Abs(dy) - hh + round;
                var ox = Mathf.Max(qx, 0);
                var oy = Mathf.Max(qy, 0);
                return Mathf.Sqrt(ox * ox + oy * oy) + Mathf.Min(Mathf.Max(qx, qy), 0) - round;
            }, color, alpha, soft);

        public Texture2D ToTexture(string name, bool clamp = false)
        {
            var texture = new Texture2D(size, size, TextureFormat.RGBA32, true)
            {
                name = name,
                wrapMode = clamp ? TextureWrapMode.Clamp : TextureWrapMode.Repeat,
                filterMode = FilterMode.Trilinear,
                anisoLevel = 6,
            };
            texture.SetPixels(pixels);
            texture.Apply(true);
            return texture;
        }
    }

    public static class Noise
    {
        static uint Hash(int x, int y, int seed)
        {
            unchecked
            {
                var h = (uint)(x * 374761393 + y * 668265263 + seed * 1274126177);
                h = (h ^ h >> 13) * 1274126177u;
                return h ^ h >> 16;
            }
        }

        public static float Value(int x, int y, int seed) => (Hash(x, y, seed) & 0xffffff) / 16777215f;

        /// <summary>Soft noise from -1 to 1. With a period it repeats after that many cells.</summary>
        public static float Soft(float x, float y, int seed, int period = 0)
        {
            var ix = Mathf.FloorToInt(x);
            var iy = Mathf.FloorToInt(y);
            var fx = x - ix;
            var fy = y - iy;
            var u = fx * fx * fx * (fx * (fx * 6 - 15) + 10);
            var v = fy * fy * fy * (fy * (fy * 6 - 15) + 10);
            float Corner(int ox, int oy)
            {
                var gx = ix + ox;
                var gy = iy + oy;
                if (period > 0)
                {
                    gx = (gx % period + period) % period;
                    gy = (gy % period + period) % period;
                }
                var a = Value(gx, gy, seed) * Mathf.PI * 2;
                return Mathf.Cos(a) * (fx - ox) + Mathf.Sin(a) * (fy - oy);
            }
            return Mathf.Lerp(Mathf.Lerp(Corner(0, 0), Corner(1, 0), u), Mathf.Lerp(Corner(0, 1), Corner(1, 1), u), v) * 1.5f;
        }

        public static float Layers(float x, float y, int seed, int octaves, int period = 0)
        {
            var sum = 0f;
            var amp = .5f;
            for (var i = 0; i < octaves; i++)
            {
                sum += Soft(x, y, seed + i * 17, period) * amp;
                x *= 2;
                y *= 2;
                period *= 2;
                amp *= .5f;
            }
            return sum;
        }

        /// <summary>Distance to the nearest and second nearest of scattered points, and which one is nearest.</summary>
        public static (float near, float second, float id) Cells(float x, float y, int seed, int period, float loose = .8f)
        {
            var ix = Mathf.FloorToInt(x);
            var iy = Mathf.FloorToInt(y);
            var near = 9f;
            var second = 9f;
            var id = 0f;
            for (var oy = -1; oy <= 1; oy++)
            for (var ox = -1; ox <= 1; ox++)
            {
                var gx = ((ix + ox) % period + period) % period;
                var gy = ((iy + oy) % period + period) % period;
                var px = ix + ox + .5f + (Value(gx, gy, seed) - .5f) * loose - x;
                var py = iy + oy + .5f + (Value(gx, gy, seed + 5) - .5f) * loose - y;
                var d = Mathf.Sqrt(px * px + py * py);
                if (d < near) { second = near; near = d; id = Value(gx, gy, seed + 9); }
                else if (d < second) second = d;
            }
            return (near, second, id);
        }
    }
}
