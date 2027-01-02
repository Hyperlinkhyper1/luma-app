using System.Threading.Tasks;
using Heirloom.Art;
using UnityEngine;

namespace Heirloom.World
{
    /// <summary>The land and the water as they are drawn.</summary>
    public static class IslandGround
    {
        const float Step = .45f;
        const int Chunk = 32;

        public static void Build(IslandShape shape, Transform parent)
        {
            var n = Mathf.CeilToInt((IslandShape.Size + 6) / Step / Chunk) * Chunk;
            var origin = -n * Step * .5f;
            var heights = new float[(n + 3) * (n + 3)];
            var colors = new Color[(n + 3) * (n + 3)];
            Parallel.For(0, n + 3, z =>
            {
                for (var x = 0; x < n + 3; x++)
                {
                    var p = new Vector2(origin + (x - 1) * Step, origin + (z - 1) * Step);
                    var i = z * (n + 3) + x;
                    heights[i] = shape.Height(p);
                    var fresh = shape.Fresh(p);
                    var bank = Mathf.Clamp01(1 - (fresh - .55f) / .5f);
                    colors[i] = new Color(Mathf.Max(shape.Beach(p), fresh < 4 ? bank : 0), shape.Path(p), 0, 1);
                }
            });

            var ground = Ground();
            for (var cz = 0; cz < n / Chunk; cz++)
            for (var cx = 0; cx < n / Chunk; cx++)
            {
                var points = new Vector3[(Chunk + 1) * (Chunk + 1)];
                var normals = new Vector3[points.Length];
                var tones = new Color[points.Length];
                var top = -9f;
                for (var z = 0; z <= Chunk; z++)
                for (var x = 0; x <= Chunk; x++)
                {
                    var gx = cx * Chunk + x;
                    var gz = cz * Chunk + z;
                    float H(int ox, int oz) => heights[(gz + 1 + oz) * (n + 3) + gx + 1 + ox];
                    var i = z * (Chunk + 1) + x;
                    points[i] = new Vector3(origin + gx * Step, H(0, 0), origin + gz * Step);
                    normals[i] = new Vector3(H(-1, 0) - H(1, 0), 2 * Step, H(0, -1) - H(0, 1)).normalized;
                    var around = (H(-1, 0) + H(1, 0) + H(0, -1) + H(0, 1)) * .25f;
                    var c = colors[(gz + 1) * (n + 3) + gx + 1];
                    c.a = Mathf.Clamp01(1 - Mathf.Max(0, around - H(0, 0)) * 4);
                    tones[i] = c;
                    top = Mathf.Max(top, points[i].y);
                }
                if (top < -3.1f) continue;
                var triangles = new int[Chunk * Chunk * 6];
                var t = 0;
                for (var z = 0; z < Chunk; z++)
                for (var x = 0; x < Chunk; x++)
                {
                    var a = z * (Chunk + 1) + x;
                    var b = a + Chunk + 1;
                    triangles[t++] = a; triangles[t++] = b; triangles[t++] = b + 1;
                    triangles[t++] = a; triangles[t++] = b + 1; triangles[t++] = a + 1;
                }
                var mesh = new Mesh { name = "Ground", vertices = points, normals = normals, colors = tones, triangles = triangles };
                var made = new GameObject($"Ground {cx} {cz}");
                made.transform.SetParent(parent, false);
                made.AddComponent<MeshFilter>().sharedMesh = mesh;
                made.AddComponent<MeshRenderer>().sharedMaterial = ground;
            }
            IslandGrass.Build(shape, parent);
            Sea(parent, 0, Shore(shape));
        }

        static Material Ground()
        {
            var ground = new Material(Shader.Find("Heirloom/Ground"));
            ground.SetTexture("_Grass", Library.Texture("grass"));
            ground.SetTexture("_Sand", Library.Texture("sand"));
            ground.SetTexture("_Dirt", Library.Texture("dirt"));
            return ground;
        }

        /// <summary>A piece of land of any height. The colour says how much is sand (red) and trodden earth (green).</summary>
        public static void Land(Transform parent, Rect area, float step, System.Func<Vector2, float> height, System.Func<Vector2, Color> tone)
        {
            var nx = Mathf.CeilToInt(area.width / step);
            var nz = Mathf.CeilToInt(area.height / step);
            var points = new Vector3[(nx + 1) * (nz + 1)];
            var normals = new Vector3[points.Length];
            var tones = new Color[points.Length];
            for (var z = 0; z <= nz; z++)
            for (var x = 0; x <= nx; x++)
            {
                var p = area.min + new Vector2(x, z) * step;
                var i = z * (nx + 1) + x;
                points[i] = new Vector3(p.x, height(p), p.y);
                normals[i] = new Vector3(height(p - Vector2.right) - height(p + Vector2.right), 2, height(p - Vector2.up) - height(p + Vector2.up)).normalized;
                tones[i] = tone(p);
            }
            var triangles = new int[nx * nz * 6];
            var t = 0;
            for (var z = 0; z < nz; z++)
            for (var x = 0; x < nx; x++)
            {
                var a = z * (nx + 1) + x;
                var b = a + nx + 1;
                triangles[t++] = a; triangles[t++] = b; triangles[t++] = b + 1;
                triangles[t++] = a; triangles[t++] = b + 1; triangles[t++] = a + 1;
            }
            var made = new GameObject("Land");
            made.transform.SetParent(parent, false);
            made.AddComponent<MeshFilter>().sharedMesh = new Mesh { name = "Land", vertices = points, normals = normals, colors = tones, triangles = triangles };
            made.AddComponent<MeshRenderer>().sharedMaterial = Ground();
        }

        static Texture2D Shore(IslandShape shape)
        {
            const int size = 256;
            var pixels = new Color[size * size];
            Parallel.For(0, size, z =>
            {
                for (var x = 0; x < size; x++)
                {
                    var p = new Vector2((x + .5f) / size - .5f, (z + .5f) / size - .5f) * (IslandShape.Size + 20);
                    var coast = shape.Coast(p);
                    var v = coast < 0 ? Mathf.Clamp01(-coast / 14) : Mathf.Lerp(0, .5f, coast / 3);
                    pixels[z * size + x] = new Color(v, v, v);
                }
            });
            var t = new Texture2D(size, size, TextureFormat.RFloat, false, true) { wrapMode = TextureWrapMode.Clamp };
            t.SetPixels(pixels);
            t.Apply();
            return t;
        }

        public static GameObject Sea(Transform parent, float height, Texture2D shore = null, float half = 260, Vector2 drift = default)
        {
            var mesh = new Mesh
            {
                name = "Sea",
                vertices = new[] { new Vector3(-half, 0, -half), new Vector3(-half, 0, half), new Vector3(half, 0, half), new Vector3(half, 0, -half) },
                triangles = new[] { 0, 1, 2, 0, 2, 3 },
            };
            var made = new GameObject("Sea");
            made.transform.SetParent(parent, false);
            made.transform.localPosition = new Vector3(0, height, 0);
            made.AddComponent<MeshFilter>().sharedMesh = mesh;
            var m = new Material(Shader.Find("Heirloom/Water"));
            m.SetVector("_Speed", drift);
            if (shore)
            {
                m.SetTexture("_Shore", shore);
                m.SetVector("_ShoreRect", new Vector4(0, 0, IslandShape.Size + 20, IslandShape.Size + 20));
            }
            var r = made.AddComponent<MeshRenderer>();
            r.sharedMaterial = m;
            r.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
            return made;
        }
    }
}
