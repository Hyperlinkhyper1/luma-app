using System.Collections.Generic;
using Heirloom.Art;
using Heirloom.Game;
using UnityEngine;

namespace Heirloom.UI
{
    /// <summary>Pictures of things, taken of their own models far away from the scene.</summary>
    public static class Icons
    {
        const int Layer = 30;
        static readonly Dictionary<string, Texture2D> made = new();

        static readonly Dictionary<string, (string model, Vector3 turn)> Poses = new()
        {
            ["wood"] = ("log", new(0, 28, 0)),
            ["stone"] = ("pebble", new(0, 20, 0)),
            ["branch"] = ("branch", new(0, -30, 0)),
            ["shell"] = ("shell_a", new(58, 180, 0)),
            ["axe"] = ("axe", new(0, 62, -38)),
            ["pickaxe"] = ("pickaxe", new(0, 62, -38)),
            ["hat"] = ("straw_hat", new(-10, 0, 8)),
            ["journal"] = ("journal", new(-42, 24, 0)),
            ["photo"] = ("photo", new(0, 14, 0)),
            ["weed"] = ("weed_a", new(-14, 20, 0)),
            ["sap"] = ("sap", new(0, 20, 0)),
            ["sapling"] = ("sapling", new(0, 20, 0)),
            ["pine_sapling"] = ("pine_sapling", new(0, 10, 0)),
            ["bedroll"] = ("bedroll", new(-10, 150, 0)),
            ["crate"] = ("crate", new(0, 32, 0)),
            ["lantern"] = ("lantern", new(0, 20, 0)),
            ["chest"] = ("chest", new(0, 28, 0)),
            ["barrel"] = ("barrel", new(0, 0, 0)),
            ["suitcase"] = ("suitcase", new(0, 24, 0)),
            ["seat"] = ("log", new(0, 28, 0)),
            ["rug"] = ("rug", new(-38, 0, 0)),
            ["coins"] = ("coins", new(0, 0, 0)),
        };

        public static Texture2D Get(string name)
        {
            if (made.TryGetValue(name, out var t) && t) return t;
            return made[name] = Take(name);
        }

        static Texture2D Take(string name)
        {
            const int size = 192;
            var (model, turn) = Poses[name];
            var at = new Vector3(0, -900, 0);
            var thing = name == "chest" ? Furniture.Spawn(name, null) : Library.Spawn(model);
            foreach (var part in thing.GetComponentsInChildren<Transform>()) part.gameObject.layer = Layer;
            thing.transform.SetPositionAndRotation(at, Quaternion.Euler(turn));
            // Fills the picture with it, whatever shape it has.
            var look = Quaternion.Euler(24, 0, 0);
            var back = Quaternion.Inverse(look);
            var low = Vector3.positiveInfinity;
            var high = Vector3.negativeInfinity;
            foreach (var f in thing.GetComponentsInChildren<MeshFilter>())
                foreach (var v in f.sharedMesh.vertices)
                {
                    var p = back * f.transform.TransformPoint(v);
                    low = Vector3.Min(low, p);
                    high = Vector3.Max(high, p);
                }
            var holder = new GameObject("Icon camera");
            var cam = holder.AddComponent<Camera>();
            cam.enabled = false;
            cam.cullingMask = 1 << Layer;
            cam.clearFlags = CameraClearFlags.SolidColor;
            cam.backgroundColor = Color.clear;
            cam.orthographic = true;
            cam.orthographicSize = Mathf.Max(high.x - low.x, high.y - low.y) * .55f;
            cam.nearClipPlane = .01f;
            cam.farClipPlane = 20;
            cam.transform.SetPositionAndRotation(look * ((low + high) * .5f) - look * Vector3.forward * 5, look);
            var target = RenderTexture.GetTemporary(size, size, 24, RenderTextureFormat.ARGB32, RenderTextureReadWrite.sRGB, 4);
            cam.targetTexture = target;
            var player = Shader.GetGlobalVector("_HPlayer");
            Shader.SetGlobalVector("_HPlayer", Vector4.zero);
            cam.Render();
            Shader.SetGlobalVector("_HPlayer", player);
            var before = RenderTexture.active;
            RenderTexture.active = target;
            var t = new Texture2D(size, size, TextureFormat.RGBA32, true) { name = "icon-" + name };
            t.ReadPixels(new Rect(0, 0, size, size), 0, 0);
            t.Apply();
            RenderTexture.active = before;
            cam.targetTexture = null;
            RenderTexture.ReleaseTemporary(target);
            Object.DestroyImmediate(holder);
            Object.DestroyImmediate(thing);
            return t;
        }
    }
}
