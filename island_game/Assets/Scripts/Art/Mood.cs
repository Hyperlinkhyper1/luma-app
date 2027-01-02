using UnityEngine;

namespace Heirloom.Art
{
    /// <summary>The light of a place: the sun, the sky's own light and the haze in the distance.</summary>
    public static class Mood
    {
        public static void Set(Light sun, Vector3 angles, string sunColor, float strength, string sky, string ground, string haze,
            float hazeFrom = 60, float hazeTo = 160, float hazeAmount = 1, string shade = "#53606e")
        {
            sun.type = LightType.Directional;
            sun.shadows = LightShadows.Soft;
            sun.shadowStrength = .76f;
            sun.transform.rotation = Quaternion.Euler(angles);
            sun.color = Blob.Hex(sunColor);
            sun.intensity = strength;
            Shader.SetGlobalVector("_HSky", Blob.Hex(sky).linear);
            Shader.SetGlobalVector("_HGround", Blob.Hex(ground).linear);
            Shader.SetGlobalVector("_HShade", Blob.Hex(shade).linear);
            var fog = Blob.Hex(haze).linear;
            fog.a = hazeAmount;
            Shader.SetGlobalVector("_HFog", fog);
            Shader.SetGlobalVector("_HFogRange", new Vector4(hazeFrom, hazeTo));
            Shader.SetGlobalVector("_HWind", new Vector4(.45f, 0));
        }

        public static void Day(Light sun) =>
            Set(sun, new Vector3(47, 34, 0), "#ffebc4", 1.12f, "#95b2c8", "#6d7a58", "#b0dfe8", 55, 165, .82f, "#4c5f63");
    }
}
