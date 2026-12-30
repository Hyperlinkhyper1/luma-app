using System.Collections.Generic;
using UnityEngine;

namespace Heirloom.Art
{
    public enum Eyes { Open, Shut, Happy, Wide, Sad }
    public enum Mouth { Smile, Talk, Round, Flat, Grin }

    /// <summary>Paints faces: eyes, brows, cheeks and mouth, which the head's material lays over the front.</summary>
    public static class Faces
    {
        public const int EyeStyles = 4;
        public static readonly Vector4 Rect = new(0, .27f, .64f, .64f);
        static readonly Dictionary<string, Texture2D> made = new();

        public static Texture2D Get(int style, Color iris, Color brow, Eyes eyes, Mouth mouth)
        {
            var key = $"{style}/{ColorUtility.ToHtmlStringRGB(iris)}/{ColorUtility.ToHtmlStringRGB(brow)}/{eyes}/{mouth}";
            if (made.TryGetValue(key, out var t) && t) return t;
            return made[key] = Paint(style, iris, brow, eyes, mouth).ToTexture("face", true);
        }

        static Paper Paint(int style, Color iris, Color brow, Eyes eyes, Mouth mouth)
        {
            var ink = Blob.Hex("#3a2830");
            var blush = Blob.Hex("#ff8f8a");
            // Clear all over, but already pink where the cheeks come, so that their soft edge does not turn dark.
            var c = new Paper(512, Color.clear).Each((u, v, _) => v < .45f && Mathf.Abs(u - .5f) > .2f ? new Color(blush.r, blush.g, blush.b, 0) : new Color(ink.r, ink.g, ink.b, 0));
            foreach (var s in new[] { -1, 1 })
            {
                var x = .5f + s * .205f;
                const float y = .515f;
                c.Oval(.5f + s * .315f, .385f, .064f, .043f, 0, blush, .5f, .04f);
                switch (eyes)
                {
                    case Eyes.Shut:
                        Arc(c, x, y - .012f, .052f, .016f, -1, .014f, ink);
                        c.Line(x + s * .046f, y - .012f, x + s * .068f, y - .002f, .01f, ink);
                        break;
                    case Eyes.Happy:
                        Arc(c, x, y - .03f, .054f, .046f, 1, .016f, ink);
                        break;
                    default:
                    {
                        // A dark oval, a little of the eye's own colour at the bottom and one light: no more than that.
                        var rx = style == 1 ? .055f : .046f;
                        var ry = (style == 1 ? .06f : style == 2 ? .062f : .078f) * (eyes == Eyes.Wide ? 1.12f : eyes == Eyes.Sad ? .9f : 1);
                        c.Oval(x, y, rx, ry, 0, ink);
                        c.Oval(x, y - ry * .42f, rx * .68f, ry * .4f, 0, iris, .95f, .012f);
                        c.Oval(x - rx * .18f, y + ry * .44f, rx * .42f, ry * .27f, 0, Color.white);
                        if (style == 2) c.Line(x - s * rx * 1.05f, y + ry * .7f, x + s * rx * 1.4f, y + ry * .68f, .017f, ink);
                        if (style == 3)
                        {
                            c.Line(x + s * rx * .72f, y + ry * .62f, x + s * rx * 1.5f, y + ry * .98f, .012f, ink);
                            c.Line(x + s * rx * .9f, y + ry * .3f, x + s * rx * 1.6f, y + ry * .5f, .011f, ink);
                        }
                        break;
                    }
                }
                var by = y + (eyes == Eyes.Wide ? .146f : .128f);
                var tilt = eyes == Eyes.Sad ? -.02f : 0;
                c.Line(x - s * .024f, by - tilt, x + s * .03f, by + tilt, .015f, Color.Lerp(brow, ink, .2f));
            }
            const float my = .322f;
            switch (mouth)
            {
                case Mouth.Smile: Arc(c, .5f, my + .006f, .05f, .026f, -1, .015f, ink); break;
                case Mouth.Flat: c.Line(.468f, my, .532f, my, .015f, ink); break;
                case Mouth.Round:
                    c.Oval(.5f, my - .005f, .026f, .032f, 0, ink);
                    c.Oval(.5f, my - .015f, .016f, .015f, 0, Blob.Hex("#e2736b"));
                    break;
                default:
                {
                    var w = mouth == Mouth.Grin ? .068f : .045f;
                    var h = mouth == Mouth.Grin ? .062f : .046f;
                    c.Shape(.5f, my + .018f, .1f, (dx, dy) => Mathf.Max((Mathf.Sqrt(dx * dx / (w * w) + dy * dy / (h * h)) - 1) * h, dy - .004f), ink);
                    c.Shape(.5f, my + .018f, .1f, (dx, dy) => Mathf.Max((Mathf.Sqrt(dx * dx + (dy + h * .95f) * (dy + h * .95f)) - w * .62f),
                        (Mathf.Sqrt(dx * dx / (w * w) + dy * dy / (h * h)) - .82f) * h), Blob.Hex("#ea7f78"));
                    break;
                }
            }
            return c;
        }

        static void Arc(Paper c, float x, float y, float half, float bend, int up, float width, Color ink)
        {
            var px = x - half;
            var py = y;
            for (var i = 1; i <= 10; i++)
            {
                var t = i / 10f * 2 - 1;
                var nx = x + t * half;
                var ny = y + up * bend * (1 - t * t);
                c.Line(px, py, nx, ny, width, ink);
                px = nx;
                py = ny;
            }
        }
    }
}
