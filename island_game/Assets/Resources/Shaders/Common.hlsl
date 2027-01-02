#ifndef HEIRLOOM_COMMON
#define HEIRLOOM_COMMON

#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

float4 _HSky;
float4 _HGround;
float4 _HShade;
float4 _HFog;
float4 _HFogRange;
float4 _HPlayer;
float4 _HWind;

/* The soft dark in corners and under things that URP works out from the depth of the picture. */
half Corners(float4 positionCS)
{
#if defined(_SCREEN_SPACE_OCCLUSION)
    return SampleAmbientOcclusion(GetNormalizedScreenSpaceUV(positionCS));
#else
    return 1;
#endif
}

/* Broad organic meadow patches shared by the ground and the 3D grass blades so roots vanish seamlessly. */
half3 MeadowTint(float2 p)
{
    float w1 = sin(p.x * 0.14 + sin(p.y * 0.11) * 1.9) * cos(p.y * 0.13 - sin(p.x * 0.09) * 1.7);
    float w2 = sin(p.x * 0.37 - p.y * 0.29 + sin(p.y * 0.23) * 1.4);
    float patch = saturate(0.5 + w1 * 0.34 + w2 * 0.16);
    half3 coolMoss = half3(0.82, 0.91, 0.78);
    half3 warmSun  = half3(1.13, 1.08, 0.86);
    return lerp(coolMoss, warmSun, patch);
}

half3 Lit(half3 albedo, float3 positionWS, half3 n, half ao, half gloss, half rimAmount, half sss)
{
    half3 v = normalize(GetCameraPositionWS() - positionWS);
    Light sun = GetMainLight(TransformWorldToShadowCoord(positionWS), positionWS, half4(1, 1, 1, 1));
    half ndl = dot(n, sun.direction);
    /* Soft storybook terminator with luminous, never-crushed shadows. */
    half wrapDiff = smoothstep(-0.30, 0.68, ndl);
    half shadow = lerp(1, sun.shadowAttenuation, smoothstep(-0.16, 0.10, ndl));
    half lit = wrapDiff * shadow;

    half occ = saturate(ao);
    half3 ambient = lerp(_HGround.rgb, _HSky.rgb, n.y * 0.5 + 0.5);
    /* Grounding crevice occlusion and gentle cool-tinted shadow shift while keeping shadows painterly and readable. */
    half3 shadeTint = lerp(_HShade.rgb, half3(1, 1, 1), lerp(0.18, 1.0, pow(occ, 0.78)));
    half3 shadowShift = lerp(lerp(_HShade.rgb, half3(1, 1, 1), 0.74), half3(1, 1, 1), lit);
    half3 light = ambient * shadeTint * shadowShift + sun.color * lit * lerp(0.56, 1.0, occ);

#if defined(_ADDITIONAL_LIGHTS)
    uint count = GetAdditionalLightsCount();
    for (uint i = 0u; i < count; ++i)
    {
        Light l = GetAdditionalLight(i, positionWS, half4(1, 1, 1, 1));
        light += l.color * smoothstep(-0.32, 0.72, dot(n, l.direction)) * min(l.distanceAttenuation, 3.2) * lerp(0.6, 1, occ);
    }
#endif

    half3 color = albedo * light;

    /* Warm sunlit translucency for painterly tree canopies, flowers, and grass tips. */
    if (sss > 0.001)
    {
        half canopyWrap = saturate(ndl * 0.50 + 0.50) * lerp(0.32, 1.0, sun.shadowAttenuation);
        half back = pow(saturate(dot(v, -sun.direction)), 2.4) * 0.30 * sun.shadowAttenuation;
        half topGlow = saturate(n.y * 0.45 + 0.60);
        color += albedo * sun.color * half3(1.16, 1.08, 0.60) * sss * (canopyWrap * topGlow + back) * lerp(0.45, 1.0, occ);
    }

    half fresnel = 1 - saturate(dot(n, v));
    half3 rimTint = lerp(half3(1, 1, 1), sun.color * half3(1.06, 1.02, 0.90), 0.52);
    color += albedo * rimTint * rimAmount * smoothstep(0.58, 1, fresnel) * (0.22 + 0.78 * lit) * (n.y * 0.45 + 0.55) * occ;

    half3 h = normalize(sun.direction + v);
    half shine = pow(saturate(dot(n, h)), 84) * 1.0 + pow(saturate(dot(n, h)), 14) * 0.14;
    color += gloss * shine * (0.18 + 0.82 * lit) * sun.color;

    /* A made-up world to mirror: bright sky, a soft horizon and dark ground. */
    half3 r = reflect(-v, n);
    half3 mirror = lerp(_HGround.rgb * 0.55, lerp(half3(1, 0.96, 0.88), _HSky.rgb * 1.45, smoothstep(0.05, 0.7, r.y)), smoothstep(-0.12, 0.1, r.y));
    half much = gloss * lerp(0.08, 0.70, pow(fresnel, 3)) * lerp(0.45, 1, occ);
    color = lerp(color, mirror, much);
    return color;
}

half3 Haze(half3 color, float3 positionWS)
{
    float far = distance(positionWS, GetCameraPositionWS());
    return lerp(color, _HFog.rgb, smoothstep(_HFogRange.x, _HFogRange.y, far) * _HFog.a);
}

/* Leaves a hole in whatever stands between the camera and the player. _HPlayer.w is how wide, 0 for none. */
void SeeThrough(float3 positionWS, float2 pixel, half amount)
{
    if (amount * _HPlayer.w <= 0) return;
    float3 eye = GetCameraPositionWS();
    float3 to = _HPlayer.xyz - eye;
    float reach = length(to);
    to /= reach;
    float along = dot(positionWS - eye, to);
    if (along > reach - 0.75) return;
    float off = length(positionWS - eye - to * along);
    const float grid[16] = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 };
    uint2 cell = uint2(pixel) & 3;
    clip(smoothstep(0.75 * _HPlayer.w, 1.55 * _HPlayer.w, off) + 0.12 - (grid[cell.y * 4 + cell.x] + 0.5) / 16);
}

float3 Wind(float3 positionWS, float amount, float height)
{
    float t = _Time.y;
    float gust = sin(t * 0.75 + positionWS.x * 0.13 + positionWS.z * 0.09) * 0.45 + 0.75;
    float2 push = float2(sin(t * 1.85 + positionWS.x * 0.85 + positionWS.y * 0.65), cos(t * 1.55 + positionWS.z * 0.85 + positionWS.y * 0.5));
    positionWS.xz += push * gust * amount * height * (0.35 + _HWind.x);
    return positionWS;
}

#endif
