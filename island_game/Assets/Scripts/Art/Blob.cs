using UnityEngine;

namespace Heirloom.Art
{
    public static class Blob
    {
        public static Color Hex(string hex) => ColorUtility.TryParseHtmlString(hex, out var c) ? c : Color.magenta;
    }
}
