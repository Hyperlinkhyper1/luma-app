using System.Collections.Generic;
using UnityEngine;

namespace Heirloom.Art
{
    /// <summary>What each material name in a model means.</summary>
    public static class Materials
    {
        public readonly struct Spec
        {
            public readonly string texture;
            public readonly float scale, gloss, rim, sway, glow;
            public readonly bool leaf, see;

            public Spec(string texture, float scale = 1, float gloss = 0, float rim = .16f, float sway = 0, float glow = 0, bool leaf = false, bool see = false)
            {
                this.texture = texture;
                this.scale = scale;
                this.gloss = gloss;
                this.rim = rim;
                this.sway = sway;
                this.glow = glow;
                this.leaf = leaf;
                this.see = see;
            }
        }

        public static readonly Dictionary<string, Spec> Specs = new()
        {
            ["matte"] = new("plain", .7f),
            ["paint"] = new("plain", .5f, .16f, .2f),
            ["gloss"] = new("plain", .3f, .75f, .25f),
            ["metal"] = new("plain", .6f, .6f, .3f),
            ["chrome"] = new("plain", .6f, 1, .3f),
            ["skin"] = new("plain", 1.2f, 0, .26f),
            ["nose"] = new("plain", 1.2f, .05f, .26f),
            ["wood"] = new("wood", .9f, .05f),
            ["planks"] = new("planks", .8f, .04f),
            ["floor"] = new("floor", .5f, .1f),
            ["bark"] = new("bark", 1.1f, see: true),
            ["rings"] = new("rings", 6),
            ["leaves"] = new("leaf", 1, 0, .2f, .02f, leaf: true, see: true),
            ["leafcore"] = new("plain", 1, 0, 0, .02f, see: true),
            ["needles"] = new("needle", 1, 0, .2f, .014f, leaf: true, see: true),
            ["plant"] = new("blade", 1, 0, .2f, .05f, leaf: true),
            ["petal"] = new("petal", 1, 0, .2f, .05f, leaf: true),
            ["stone"] = new("stone", .8f, .04f, .22f),
            ["cloth"] = new("cloth", 2.2f),
            ["stripes"] = new("stripes", 2.6f),
            ["dots"] = new("dots", 2.6f),
            ["checks"] = new("checks", 2.6f),
            ["hair"] = new("hair", 2.4f, .12f, .24f),
            ["strands"] = new("hair", 2.4f, .12f, .24f),
            ["tent"] = new("canvas", .5f, 0, .1f, see: true),
            ["wallpaper"] = new("wallpaper", .62f, 0, 0),
            ["plaster"] = new("plaster", .4f, 0, .04f),
            ["marble"] = new("marble", .42f, .35f, .05f),
            ["asphalt"] = new("asphalt", .3f, .03f, 0),
            ["pavement"] = new("pavement", .42f, .02f, .03f),
            ["bricks"] = new("bricks", .62f, 0, .04f),
            ["roof"] = new("roof", .55f, .03f, .1f),
            ["straw"] = new("straw", 2.4f),
            ["glass"] = new("glass", .4f, 1, .3f),
            ["blanket"] = new("blanket", .95f),
            ["glow"] = new("plain", 1, 0, 0, glow: .6f),
            ["cloud"] = new("plain", .1f, 0, .3f, glow: .3f),
            ["puff"] = new("plain", 1, 0, 0, glow: .45f),
            ["water"] = new("plain", 1, 1, .4f, glow: .1f),
            ["rug"] = new("rug", 1),
            ["hill"] = new("plain", 2, 0, 0),
            ["night"] = new("plain", 1, 0, 0),
            ["top"] = new("cloth", 2.2f),
            ["bottom"] = new("cloth", 2.4f),
            ["shoe"] = new("plain", 1, .2f),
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
            var m = new Material(Shader.Find("Heirloom/Toon")) { name = name, enableInstancing = true };
            m.SetTexture("_MainTex", Library.Texture(spec.texture));
            m.SetColor("_Tint", name == "night" ? Color.black : tint);
            m.SetFloat("_Scale", spec.scale);
            m.SetFloat("_Gloss", spec.gloss);
            m.SetFloat("_Rim", spec.rim);
            m.SetFloat("_Sway", spec.sway);
            m.SetFloat("_See", spec.see ? 1 : 0);
            m.SetFloat("_Leaf", spec.leaf ? 1 : 0);
            m.SetFloat("_Two", spec.leaf ? 0 : 2);
            m.SetColor("_Glow", Color.white * spec.glow);
            return m;
        }
    }
}
