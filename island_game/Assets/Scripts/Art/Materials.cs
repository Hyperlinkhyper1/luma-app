using System.Collections.Generic;
using UnityEngine;

namespace Heirloom.Art
{
    /// <summary>What each material name in a model means.</summary>
    public static class Materials
    {
        public readonly struct Spec
        {
            public readonly string texture, shader;
            public readonly float scale, gloss, rim, sway, glow, sss;
            public readonly bool leaf, see;

            public Spec(string texture, float scale = 1, float gloss = 0, float rim = .14f, float sway = 0, float glow = 0,
                bool leaf = false, bool see = false, float sss = 0, string shader = "Heirloom/Toon")
            {
                this.texture = texture;
                this.shader = shader;
                this.scale = scale;
                this.gloss = gloss;
                this.rim = rim;
                this.sway = sway;
                this.glow = glow;
                this.leaf = leaf;
                this.see = see;
                this.sss = sss;
            }
        }

        public static readonly Dictionary<string, Spec> Specs = new()
        {
            ["matte"] = new("plain", .7f),
            ["paint"] = new("plain", .5f, .14f, .18f),
            ["gloss"] = new("plain", .3f, .72f, .22f),
            ["metal"] = new("plain", .6f, .58f, .26f),
            ["chrome"] = new("plain", .6f, .95f, .28f),
            ["skin"] = new("plain", 1.2f, 0, .24f, sss: .06f),
            ["nose"] = new("plain", 1.2f, .05f, .24f, sss: .08f),
            ["wood"] = new("wood", .9f, .05f, .12f),
            ["planks"] = new("planks", .8f, .04f, .12f),
            ["floor"] = new("floor", .5f, .09f, .1f),
            ["bark"] = new("bark", 1.1f, 0, .1f, see: true),
            ["rings"] = new("rings", 6, 0, .1f),
            ["canopy"] = new("canopy", 1, 0, .14f, .022f, leaf: true, see: true, sss: .36f, shader: "Heirloom/Foliage"),
            ["pine"] = new("pine", 1, 0, .12f, .016f, leaf: true, see: true, sss: .28f, shader: "Heirloom/Foliage"),
            ["leaves"] = new("leaf", 1, 0, .16f, .02f, leaf: true, see: true, sss: .26f),
            ["leafcore"] = new("canopy_core", 1.6f, 0, 0, .02f, see: true, sss: .12f),
            ["needles"] = new("needle", 1, 0, .16f, .014f, leaf: true, see: true, sss: .22f),
            ["plant"] = new("blade", 1, 0, .14f, .045f, leaf: true, sss: .28f),
            ["petal"] = new("petal", 1, 0, .16f, .045f, leaf: true, sss: .24f),
            ["stone"] = new("stone", .85f, .04f, .16f),
            ["cloth"] = new("cloth", 2.2f, 0, .14f),
            ["stripes"] = new("stripes", 2.6f, 0, .14f),
            ["dots"] = new("dots", 2.6f, 0, .14f),
            ["checks"] = new("checks", 2.6f, 0, .14f),
            ["hair"] = new("hair", 2.4f, .14f, .24f),
            ["strands"] = new("hair", 2.4f, .14f, .24f),
            ["tent"] = new("canvas", .5f, 0, .1f, see: true),
            ["wallpaper"] = new("wallpaper", .62f, 0, 0),
            ["plaster"] = new("plaster", .45f, 0, .04f),
            ["marble"] = new("marble", .42f, .32f, .05f),
            ["asphalt"] = new("asphalt", .3f, .03f, 0),
            ["pavement"] = new("pavement", .42f, .02f, .04f),
            ["bricks"] = new("bricks", .62f, 0, .05f),
            ["roof"] = new("roof", .58f, .04f, .1f),
            ["straw"] = new("straw", 2.4f, 0, .1f),
            ["glass"] = new("glass", .4f, .95f, .28f),
            ["blanket"] = new("blanket", .95f, 0, .12f),
            ["glow"] = new("plain", 1, 0, 0, glow: .75f),
            ["cloud"] = new("plain", .1f, 0, .28f, glow: .28f),
            ["puff"] = new("plain", 1, 0, 0, glow: .38f),
            ["water"] = new("plain", 1, 1, .38f, glow: .1f),
            ["rug"] = new("rug", 1, 0, .1f),
            ["hill"] = new("plain", 2, 0, 0),
            ["night"] = new("plain", 1, 0, 0),
            ["top"] = new("cloth", 2.2f, 0, .14f),
            ["bottom"] = new("cloth", 2.4f, 0, .14f),
            ["shoe"] = new("plain", 1, .18f, .14f),
        };

        static readonly Dictionary<string, Material> made = new();

        public static Material Get(string name)
        {
            if (made.TryGetValue(name, out var m) && m) return m;
            return made[name] = Make(name, Color.white);
        }

        /// <summary>A material of its own, for clothes and hair in the player's colours.</summary>
        public static Material Make(string name, Color tint)
        {
            var spec = Specs[name];
            var m = new Material(Shader.Find(spec.shader)) { name = name, enableInstancing = true };
            m.SetTexture("_MainTex", Library.Texture(spec.texture));
            m.SetColor("_Tint", name == "night" ? Color.black : tint);
            m.SetFloat("_Scale", spec.scale);
            m.SetFloat("_Gloss", spec.gloss);
            m.SetFloat("_Rim", spec.rim);
            m.SetFloat("_Sway", spec.sway);
            m.SetFloat("_See", spec.see ? 1 : 0);
            m.SetFloat("_Leaf", spec.leaf ? 1 : 0);
            m.SetFloat("_Two", spec.leaf ? 0 : 2);
            m.SetFloat("_Sss", spec.sss);
            m.SetColor("_Glow", Color.white * spec.glow);
            return m;
        }
    }
}
