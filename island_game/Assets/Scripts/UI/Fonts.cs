using System.Collections.Generic;
using UnityEngine;
using UnityEngine.TextCore.Text;
using UnityEngine.UIElements;

namespace Heirloom.UI
{
    /// <summary>The game's letters. What its own fonts lack, such as Chinese, comes from the computer's fonts.</summary>
    public static class Fonts
    {
        static FontAsset normal, bold, hand, handSpare;
        static Font handFont;

        public static FontDefinition Normal => FontDefinition.FromSDFFont(normal ? normal : normal = Make("Outfit-Regular", "Regular"));
        public static FontDefinition Bold => FontDefinition.FromSDFFont(bold ? bold : bold = Make("Outfit-Bold", "Bold"));

        static FontAsset Make(string name, string style)
        {
            var made = FontAsset.CreateFontAsset(Resources.Load<Font>("Fonts/" + name));
            made.fallbackFontAssetTable = new List<FontAsset>();
            foreach (var family in new[] { "Microsoft YaHei UI", "Microsoft YaHei", "SimSun", "Segoe UI" })
            {
                var spare = System(family, style) ?? System(family, "Regular");
                if (spare) made.fallbackFontAssetTable.Add(spare);
            }
            return made;
        }

        static FontAsset System(string family, string style)
        {
            foreach (var path in Font.GetOSInstalledFontNames())
                if (path == family) return FontAsset.CreateFontAsset(family, style);
            return null;
        }

        /// <summary>Handwriting, in one font for the whole text: a letter with two kinds of ink looks odd.</summary>
        public static FontDefinition Hand(string text)
        {
            handFont = handFont ? handFont : Resources.Load<Font>("Fonts/NothingYouCouldDo-Regular");
            hand = hand ? hand : FontAsset.CreateFontAsset(handFont);
            var whole = true;
            foreach (var c in text) whole &= c <= ' ' || hand.HasCharacter(c, false, true);
            if (whole) return FontDefinition.FromSDFFont(hand);
            var chinese = false;
            foreach (var c in text) chinese |= c > 0x2e80;
            if (!handSpare) handSpare = System(chinese ? "KaiTi" : "Segoe Print", "Regular");
            return handSpare ? FontDefinition.FromSDFFont(handSpare) : Normal;
        }
    }
}
