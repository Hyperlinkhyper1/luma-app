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

half3 Lit(half3 albedo, float3 positionWS, half3 n, half ao, half gloss, half rimAmount)
{
    half3 v = normalize(GetCameraPositionWS() - positionWS);
    Light sun = GetMainLight(TransformWorldToShadowCoord(positionWS), positionWS, half4(1, 1, 1, 1));
    half ndl = dot(n, sun.direction);
    half lit = smoothstep(-0.2, 0.75, ndl) * 1.06 * lerp(1, sun.shadowAttenuation, smoothstep(-0.1, 0.12, ndl));
    half3 ambient = lerp(_HGround.rgb, _HSky.rgb, n.y * 0.5 + 0.5);
    half3 dark = lerp(_HShade.rgb, half3(1, 1, 1), saturate(ao * 1.1));
    half3 light = ambient * dark + sun.color * lit * lerp(0.72, 1, ao);

#if defined(_ADDITIONAL_LIGHTS)
    uint count = GetAdditionalLightsCount();
    for (uint i = 0u; i < count; ++i)
    {
        Light l = GetAdditionalLight(i, positionWS, half4(1, 1, 1, 1));
        light += l.color * smoothstep(-0.3, 0.7, dot(n, l.direction)) * min(l.distanceAttenuation, 3) * lerp(0.6, 1, ao);
    }
#endif

    half3 color = albedo * light;
    half fresnel = 1 - saturate(dot(n, v));
    color += albedo * rimAmount * smoothstep(0.55, 1, fresnel) * (0.35 + 0.65 * lit) * (n.y * 0.4 + 0.6);
    half3 h = normalize(sun.direction + v);
    half shine = pow(saturate(dot(n, h)), 90) * 1.1 + pow(saturate(dot(n, h)), 14) * 0.14;
    color += gloss * shine * (0.2 + 0.8 * lit) * sun.color;
    /* A made-up world to mirror: bright sky, a soft horizon and dark ground. */
    half3 r = reflect(-v, n);
    half3 mirror = lerp(_HGround.rgb * 0.55, lerp(half3(1, 0.97, 0.9), _HSky.rgb * 1.5, smoothstep(0.05, 0.7, r.y)), smoothstep(-0.12, 0.1, r.y));
    half much = gloss * lerp(0.1, 0.75, pow(fresnel, 3)) * lerp(0.5, 1, ao);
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
    float gust = sin(t * 0.7 + positionWS.x * 0.13 + positionWS.z * 0.09) * 0.5 + 0.7;
    float2 push = float2(sin(t * 1.9 + positionWS.x * 0.9 + positionWS.y * 0.7), cos(t * 1.6 + positionWS.z * 0.9 + positionWS.y * 0.5));
    positionWS.xz += push * gust * amount * height * (0.35 + _HWind.x);
    return positionWS;
}

#endif
