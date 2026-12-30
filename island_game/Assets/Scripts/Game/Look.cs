using System;
using Heirloom.Art;
using UnityEngine;

namespace Heirloom.Game
{
    /// <summary>What someone looks like. The player's own is part of the saved game.</summary>
    [Serializable]
    public sealed class Look
    {
        public int skin = 1, hair, hairColor = 1, eyes, eyeColor = 1, top, topColor = 1, topPattern, bottom, bottomColor = 2, shoes;
        [NonSerialized] public string[] extras = Array.Empty<string>();

        public const int HairStyles = 8;
        public static readonly string[] Skins = { "#ffe3d0", "#fbd0b0", "#eeb58c", "#d39468", "#a86c48", "#7a4b35" };
        public static readonly string[] HairColors = { "#4a3a40", "#7d4f38", "#b4703f", "#e9b858", "#d9583f", "#e8e2dc", "#e58aa6", "#5f8fc4", "#6aa77c" };
        public static readonly string[] EyeColors = { "#5a3a2e", "#8a5a34", "#4f8f5c", "#3f7fbf", "#8a65b5", "#6d7680" };
        public static readonly string[] Cloths = { "#f7f1e6", "#e8705f", "#f2b84f", "#7fbf7a", "#4f9a9b", "#5c7fc0", "#a67fc0", "#f09ab0", "#565a72" };
        public static readonly string[] Patterns = { "cloth", "stripes", "dots", "checks" };
        public static readonly string[] Tops = { "tee", "sweater", "overalls", "dress" };
        public static readonly string[] Bottoms = { "long", "short" };

        public static Look Random(int seed)
        {
            var r = new System.Random(seed);
            return new Look
            {
                skin = r.Next(Skins.Length), hair = r.Next(HairStyles), hairColor = r.Next(HairColors.Length), eyes = r.Next(Faces.EyeStyles),
                eyeColor = r.Next(EyeColors.Length), top = r.Next(Tops.Length), topColor = r.Next(Cloths.Length), topPattern = r.Next(Patterns.Length),
                bottom = r.Next(Bottoms.Length), bottomColor = r.Next(Cloths.Length), shoes = r.Next(Cloths.Length),
            };
        }

        public static Look Notary => new() { skin = 1, hair = 7, hairColor = 5, eyes = 0, eyeColor = 3, top = 9, topColor = 8, bottom = 0, bottomColor = 8, shoes = 8, extras = new[] { "moustache", "glasses", "bowler" } };
        public static Look Driver => new() { skin = 3, hair = 7, hairColor = 0, eyes = 2, eyeColor = 0, top = 9, topColor = 8, bottom = 0, bottomColor = 8, shoes = 8, extras = new[] { "driver_cap" } };
        public static Look Pilot => new() { skin = 2, hair = 2, hairColor = 4, eyes = 3, eyeColor = 2, top = 1, topColor = 2, bottom = 0, bottomColor = 4, shoes = 1, extras = new[] { "pilot_cap", "scarf" } };
    }
}
