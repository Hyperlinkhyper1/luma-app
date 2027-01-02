using System.Collections.Generic;
using Heirloom.Art;
using UnityEngine;
using UnityEngine.Rendering;

namespace Heirloom.World
{
    /// <summary>
    /// Dense, wind-combed 3D painterly grass carpet covering every meadow on the island,
    /// chunked for fast frustum culling and feathered softly along dirt paths and shores.
    /// </summary>
    public static class IslandGrass
    {
        const float ChunkSize = 14f;
        const float Cell = 0.29f;

        static float PathWobble(Vector2 p) =>
            Mathf.Sin(p.x * 2.7f + Mathf.Sin(p.y * 2.1f)) * Mathf.Sin(p.y * 2.5f + Mathf.Sin(p.x * 1.9f)) * 0.48f
            + Mathf.Sin(p.x * 6.9f + p.y * 4.3f) * Mathf.Sin(p.y * 6.1f - p.x * 2.7f) * 0.24f;

        public static void Build(IslandShape shape, Transform parent)
        {
            var shader = Shader.Find("Heirloom/Grass");
            if (!shader) return;
            var mat = new Material(shader) { name = "MeadowGrass" };
            mat.SetTexture("_Grass", Library.Texture("grass"));

            var holder = new GameObject("Meadow").transform;
            holder.SetParent(parent, false);

            var half = IslandShape.Size * 0.5f;
            var chunks = Mathf.CeilToInt(IslandShape.Size / ChunkSize);
            var start = -chunks * ChunkSize * 0.5f;

            var verts = new List<Vector3>(36000);
            var norms = new List<Vector3>(36000);
            var cols = new List<Color>(36000);
            var uvs = new List<Vector2>(36000);
            var tris = new List<int>(24000);

            var tentPos = shape.camp + new Vector2(0, 1.52f);
            var firePos = shape.camp + new Vector2(-2.35f, -1.5f);
            var stepsPos = shape.camp + new Vector2(0, -0.78f);

            for (var cz = 0; cz < chunks; cz++)
            for (var cx = 0; cx < chunks; cx++)
            {
                verts.Clear();
                norms.Clear();
                cols.Clear();
                uvs.Clear();
                tris.Clear();

                var minX = start + cx * ChunkSize;
                var minZ = start + cz * ChunkSize;
                var steps = Mathf.CeilToInt(ChunkSize / Cell);

                for (var iz = 0; iz < steps; iz++)
                for (var ix = 0; ix < steps; ix++)
                {
                    var gx = cx * steps + ix;
                    var gz = cz * steps + iz;
                    var rx = Noise.Value(gx, gz, shape.seed + 711);
                    var rz = Noise.Value(gx, gz, shape.seed + 733);
                    var p = new Vector2(minX + (ix + rx) * Cell, minZ + (iz + rz) * Cell);
                    if (Mathf.Abs(p.x) > half || Mathf.Abs(p.y) > half) continue;

                    var coast = shape.Coast(p);
                    if (coast < 2.2f) continue;
                    var beach = shape.Beach(p);
                    if (beach > 0.36f) continue;
                    var fresh = shape.Fresh(p);
                    if (fresh < 0.72f) continue;
                    if (shape.Planks(p, out _)) continue;

                    // Keep the interior of the tent, doorway flagstones, and campfire clear of blades.
                    var dt = p - tentPos;
                    if (Mathf.Abs(dt.x) < 2.24f && dt.y > -1.96f && dt.y < 2.22f) continue;
                    if ((p - firePos).sqrMagnitude < 0.62f * 0.62f) continue;
                    var ds = p - stepsPos;
                    if (Mathf.Abs(ds.x) < 1.05f && Mathf.Abs(ds.y) < 1.15f) continue;

                    var wobble = PathWobble(p) * 0.20f;
                    var path = shape.Path(p) + wobble;
                    if (path > 0.46f) continue;

                    // Feathered thinning right along the dirt path & beach edge so blades overhang organically.
                    var edgeFade = Mathf.Clamp01((0.46f - path) / 0.26f) * Mathf.Clamp01((0.36f - beach) / 0.22f);
                    var keep = Noise.Value(gx, gz, shape.seed + 757);
                    if (keep > Mathf.Lerp(0.18f, 1f, edgeFade)) continue;

                    var y = shape.Height(p);
                    var nx = shape.Height(p - Vector2.right * 0.45f) - shape.Height(p + Vector2.right * 0.45f);
                    var nz = shape.Height(p - Vector2.up * 0.45f) - shape.Height(p + Vector2.up * 0.45f);
                    var up = new Vector3(nx, 0.9f, nz).normalized;
                    if (up.y < 0.72f) continue;

                    // Organic height & sweeping combed meadow direction (like painterly wind-swept grass).
                    var meadow = Noise.Layers(p.x * 0.14f, p.y * 0.14f, shape.seed + 809, 2);
                    var lush = Mathf.Clamp01(0.65f + meadow * 0.65f) * Mathf.Lerp(0.56f, 1.0f, edgeFade);
                    var flowAngle = 0.55f + Noise.Soft(p.x * 0.11f, p.y * 0.11f, shape.seed + 823) * 0.85f;

                    var warmth = Mathf.Clamp01(0.5f + Noise.Soft(p.x * 0.26f, p.y * 0.26f, shape.seed + 853) * 0.7f + (Noise.Value(gx, gz, shape.seed + 877) - 0.5f) * 0.35f);
                    var shade = Noise.Value(gx, gz, shape.seed + 887);

                    var blades = edgeFade < 0.45f ? 3 : 4;
                    for (var b = 0; b < blades; b++)
                    {
                        var seed = (gx * 73 + gz * 199 + b * 37) ^ shape.seed;
                        var r0 = Noise.Value(seed, 1, 911);
                        var r1 = Noise.Value(seed, 2, 919);
                        var r2 = Noise.Value(seed, 3, 929);
                        var r3 = Noise.Value(seed, 4, 937);

                        // Small natural tuft offset inside the clump.
                        var spreadA = b * 2.39996f + r0 * 1.4f;
                        var spreadR = 0.025f + r1 * 0.085f;
                        var bx = p.x + Mathf.Cos(spreadA) * spreadR;
                        var bz = p.y + Mathf.Sin(spreadA) * spreadR;
                        var root = new Vector3(bx, y - 0.02f, bz);

                        // Blend sweeping meadow flow with gentle clump fan so blades read lushly from 45° above.
                        var leanAngle = Mathf.LerpAngle(flowAngle * Mathf.Rad2Deg, spreadA * Mathf.Rad2Deg, 0.38f) * Mathf.Deg2Rad;
                        var leanDir = new Vector3(Mathf.Cos(leanAngle), 0f, Mathf.Sin(leanAngle));
                        // Blade width axis faces partly toward the camera (+Z/-Z) or perpendicular to lean for rich painterly coverage.
                        var side = new Vector3(-leanDir.z, 0f, leanDir.x);

                        var height = Mathf.Lerp(0.20f, 0.40f, r2) * lush;
                        var width = Mathf.Lerp(0.056f, 0.088f, r3) * Mathf.Lerp(0.82f, 1.08f, edgeFade);
                        var bend = Mathf.Lerp(0.48f, 0.86f, r0) * height;

                        var pMid = root + up * (height * 0.56f) + leanDir * (bend * 0.38f);
                        var pTip = root + up * (height * 0.92f) + leanDir * bend;

                        var nBase = Vector3.Lerp(up, Vector3.up, 0.35f).normalized;
                        var nTip = (nBase + leanDir * 0.16f + Vector3.up * 0.25f).normalized;

                        var vBase = verts.Count;
                        var w0 = side * (width * 0.5f);
                        var w1 = side * (width * 0.32f);

                        verts.Add(root - w0);
                        verts.Add(root + w0);
                        verts.Add(pMid - w1);
                        verts.Add(pMid + w1);
                        verts.Add(pTip);

                        norms.Add(nBase);
                        norms.Add(nBase);
                        norms.Add(nBase);
                        norms.Add(nBase);
                        norms.Add(nTip);

                        var wv = Mathf.Clamp01(warmth + (r1 - 0.5f) * 0.22f);
                        var sv = Mathf.Clamp01(shade * 0.7f + r3 * 0.3f);
                        cols.Add(new Color(wv, sv, 0f, edgeFade));
                        cols.Add(new Color(wv, sv, 0f, edgeFade));
                        cols.Add(new Color(wv, sv, 0.54f, edgeFade));
                        cols.Add(new Color(wv, sv, 0.54f, edgeFade));
                        cols.Add(new Color(wv, sv, 1f, edgeFade));

                        uvs.Add(new Vector2(0f, 0f));
                        uvs.Add(new Vector2(1f, 0f));
                        uvs.Add(new Vector2(0.15f, 0.54f));
                        uvs.Add(new Vector2(0.85f, 0.54f));
                        uvs.Add(new Vector2(0.5f, 1f));

                        tris.Add(vBase + 0); tris.Add(vBase + 2); tris.Add(vBase + 1);
                        tris.Add(vBase + 1); tris.Add(vBase + 2); tris.Add(vBase + 3);
                        tris.Add(vBase + 2); tris.Add(vBase + 4); tris.Add(vBase + 3);
                    }
                }

                if (verts.Count == 0) continue;
                var mesh = new Mesh
                {
                    name = $"Grass {cx} {cz}",
                    indexFormat = verts.Count > 65000 ? IndexFormat.UInt32 : IndexFormat.UInt16,
                };
                mesh.SetVertices(verts);
                mesh.SetNormals(norms);
                mesh.SetColors(cols);
                mesh.SetUVs(0, uvs);
                mesh.SetTriangles(tris, 0);
                mesh.RecalculateBounds();

                var go = new GameObject($"Grass {cx} {cz}");
                go.transform.SetParent(holder, false);
                go.AddComponent<MeshFilter>().sharedMesh = mesh;
                var renderer = go.AddComponent<MeshRenderer>();
                renderer.sharedMaterial = mat;
                renderer.shadowCastingMode = ShadowCastingMode.Off;
                renderer.receiveShadows = true;
            }
        }
    }
}
