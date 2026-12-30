using System;
using System.Collections;
using System.Collections.Generic;
using Heirloom.Art;
using Heirloom.World;
using UnityEngine;

namespace Heirloom.Game
{
    /// <summary>A spot where the player can do something.</summary>
    public sealed class Spot
    {
        public Vector2 at;
        public float reach = 1.1f, height = 1.6f;
        public string verb;
        public Func<IEnumerator> use;
        /// <summary>Picks it up, for furniture.</summary>
        public Func<IEnumerator> lift;
        /// <summary>A way in or out, which comes before putting down what is in hand.</summary>
        public bool door;
        public Func<bool> when = () => true;
    }

    /// <summary>A place in the story, with what stands in it and where you can walk.</summary>
    public class Stage
    {
        public readonly Transform root;
        public readonly Field field = new();
        public readonly List<Spot> spots = new();
        public float distance = 12;
        public Rect view = new(-500, -500, 1000, 1000);
        public Func<Vector2, string> steps = _ => "step_wood";
        public Action<float> tick;
        /// <summary>What was put down here and can be moved, in places where that is allowed.</summary>
        public Furniture furniture;
        /// <summary>How big the hole is in what stands in front of the player.</summary>
        public Func<Vector2, float> hole = _ => 1;

        public Stage(string name) => root = new GameObject(name).transform;

        public GameObject Put(string model, float x, float y, float z, float turn = 0, float scale = 1) =>
            Library.Spawn(model, root, new Vector3(x, y, z), turn, scale);

        public Spot Add(float x, float z, string verb, Func<IEnumerator> use, float reach = 1.1f, float height = 1.6f)
        {
            var s = new Spot { at = new Vector2(x, z), verb = verb, use = use, reach = reach, height = height };
            spots.Add(s);
            return s;
        }

        public Light Lamp(float x, float y, float z, string color, float strength, float range)
        {
            var l = new GameObject("Lamp").AddComponent<Light>();
            l.transform.SetParent(root, false);
            l.transform.localPosition = new Vector3(x, y, z);
            l.type = LightType.Point;
            l.color = Blob.Hex(color);
            l.intensity = strength;
            l.range = range;
            l.shadows = LightShadows.None;
            return l;
        }

        /// <summary>A plain floor as far as you can see.</summary>
        public void Floor(float y, string color)
        {
            const float far = 80;
            var mesh = new Mesh
            {
                vertices = new[] { new Vector3(-far, 0, -far), new Vector3(-far, 0, far), new Vector3(far, 0, far), new Vector3(far, 0, -far) },
                normals = new[] { Vector3.up, Vector3.up, Vector3.up, Vector3.up },
                uv = new[] { new Vector2(-far, -far), new Vector2(-far, far), new Vector2(far, far), new Vector2(far, -far) },
                colors = new[] { Color.white, Color.white, Color.white, Color.white },
                triangles = new[] { 0, 1, 2, 0, 2, 3 },
            };
            var made = new GameObject("Floor", typeof(MeshFilter), typeof(MeshRenderer));
            made.transform.SetParent(root, false);
            made.transform.localPosition = new Vector3(0, y, 0);
            made.GetComponent<MeshFilter>().sharedMesh = mesh;
            made.GetComponent<MeshRenderer>().sharedMaterial = Materials.Make("matte", Blob.Hex(color));
        }

        public Vector3 On(Vector2 p) => new(p.x, field.floor(p), p.y);

        public void Clear()
        {
            if (Application.isPlaying) UnityEngine.Object.Destroy(root.gameObject);
            else UnityEngine.Object.DestroyImmediate(root.gameObject);
        }
    }
}
