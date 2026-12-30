using System;
using System.Collections.Generic;
using UnityEngine;

namespace Heirloom.Art
{
    /// <summary>
    /// Lets a model bend over a row of joints instead of hinging at one, like a sleeve over an elbow. The joints hang
    /// straight below or above each other, so how much of each a point follows depends on its height alone.
    /// </summary>
    public sealed class Limb
    {
        /// <summary>A joint: how high it is from the first one, and over what length the limb bends there.</summary>
        public readonly struct Bend
        {
            public readonly float at, soft;
            public Bend(float at, float soft) { this.at = at; this.soft = soft; }
        }

        readonly Bend[] bends;
        readonly bool upward;
        /// <summary>Makes what hangs below the first joint go along a little with two others, left and right, like a skirt with legs.</summary>
        readonly Vector3? sides;
        readonly Dictionary<(string, float), Mesh> made = new();

        public Limb(bool upward, Vector3? sides, params Bend[] bends)
        {
            this.upward = upward;
            this.sides = sides;
            this.bends = bends;
        }

        Mesh Fit(string model, float from)
        {
            if (made.TryGetValue((model, from), out var known) && known) return known;
            var mesh = UnityEngine.Object.Instantiate(Library.Model(model).mesh);
            mesh.name = model + " (bends)";
            var points = mesh.vertices;
            var weights = new BoneWeight[points.Length];
            for (var i = 0; i < points.Length; i++)
            {
                var y = points[i].y + from;
                var w = new BoneWeight { boneIndex0 = 0, weight0 = 1 };
                for (var k = 0; k < bends.Length; k++)
                {
                    var past = Mathf.SmoothStep(0, 1, ((upward ? y - bends[k].at : bends[k].at - y) + bends[k].soft) / (2 * bends[k].soft));
                    if (past <= 0) break;
                    w = new BoneWeight { boneIndex0 = k, weight0 = 1 - past, boneIndex1 = k + 1, weight1 = past };
                }
                if (sides != null && y < 0)
                {
                    var along = Mathf.SmoothStep(0, .6f, -y / .08f);
                    var right = Mathf.SmoothStep(0, 1, points[i].x / .16f + .5f);
                    w = new BoneWeight { boneIndex0 = 0, weight0 = 1 - along, boneIndex1 = bends.Length + 1, weight1 = along * (1 - right), boneIndex2 = bends.Length + 2, weight2 = along * right };
                }
                weights[i] = w;
            }
            mesh.boneWeights = weights;
            var binds = new List<Matrix4x4> { Matrix4x4.Translate(new Vector3(0, from, 0)) };
            foreach (var b in bends) binds.Add(Matrix4x4.Translate(new Vector3(0, from - b.at, 0)));
            if (sides is { } s) foreach (var x in new[] { -s.x, s.x }) binds.Add(Matrix4x4.Translate(new Vector3(-x, from - s.y, 0)));
            mesh.bindposes = binds.ToArray();
            return made[(model, from)] = mesh;
        }

        /// <param name="from">How high the model's own middle is from the first joint.</param>
        public GameObject Spawn(string model, float from, Transform[] joints, Func<string, Material> dress)
        {
            var item = Library.Model(model);
            var thing = new GameObject(model);
            thing.transform.SetParent(joints[0], false);
            var skin = thing.AddComponent<SkinnedMeshRenderer>();
            skin.sharedMesh = Fit(model, from);
            skin.bones = joints;
            skin.rootBone = joints[0];
            skin.quality = SkinQuality.Bone4;
            skin.localBounds = new Bounds(new Vector3(0, -.06f, 0), Vector3.one * .62f);
            var shared = new Material[item.materials.Length];
            for (var i = 0; i < shared.Length; i++) shared[i] = dress?.Invoke(item.materials[i]) ?? Materials.Get(item.materials[i]);
            skin.sharedMaterials = shared;
            return thing;
        }
    }
}
