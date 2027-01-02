using System;
using System.Collections.Generic;
using UnityEngine;

namespace Heirloom.Art
{
    /// <summary>The models and textures as they were baked into the build.</summary>
    public sealed class Catalogue : ScriptableObject
    {
        [Serializable]
        public sealed class Item
        {
            public string name;
            public Mesh mesh;
            public string[] materials;
        }

        public List<Item> models = new();
        public List<Texture2D> textures = new();
    }

    /// <summary>Hands out models by name: the baked one, or a freshly made one while working in the editor.</summary>
    public static class Library
    {
        static readonly Dictionary<string, Catalogue.Item> models = new();
        static readonly Dictionary<string, Texture2D> textures = new();
        static bool loaded;

        static void Load()
        {
            if (loaded) return;
            loaded = true;
            var baked = Resources.Load<Catalogue>("Generated/Catalogue");
            if (!baked) return;
            foreach (var m in baked.models) if (m.mesh) models[m.name] = m;
            foreach (var t in baked.textures) if (t) textures[t.name] = t;
        }

        public static void Forget()
        {
            models.Clear();
            textures.Clear();
            loaded = true;
        }

        public static Texture2D Texture(string name)
        {
            Load();
            if (textures.TryGetValue(name, out var t) && t) return t;
            return textures[name] = Textures.All[name]().ToTexture(name, name is "canopy" or "pine");
        }

        public static Catalogue.Item Model(string name)
        {
            Load();
            if (models.TryGetValue(name, out var m) && m.mesh) return m;
            var mesh = Glb.Load(name, out var materials);
            return models[name] = new Catalogue.Item { name = name, mesh = mesh, materials = materials };
        }

        /// <summary>Puts a model in the scene.</summary>
        public static GameObject Spawn(string name, Transform parent = null, Vector3 position = default, float turn = 0,
            float scale = 1, Func<string, Material> dress = null)
        {
            var item = Model(name);
            var made = new GameObject(name);
            made.transform.SetParent(parent, false);
            made.transform.localPosition = position;
            made.transform.localRotation = Quaternion.Euler(0, turn, 0);
            made.transform.localScale = Vector3.one * scale;
            made.AddComponent<MeshFilter>().sharedMesh = item.mesh;
            var shared = new Material[item.materials.Length];
            for (var i = 0; i < shared.Length; i++) shared[i] = dress?.Invoke(item.materials[i]) ?? Materials.Get(item.materials[i]);
            made.AddComponent<MeshRenderer>().sharedMaterials = shared;
            return made;
        }
    }
}
