Shader "Heirloom/Ground"
{
    Properties
    {
        _Grass ("Grass", 2D) = "white" {}
        _Sand ("Sand", 2D) = "white" {}
        _Dirt ("Dirt", 2D) = "white" {}
        _GrassTint ("Grass tint", Color) = (1,1,1,1)
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "Opaque" "Queue" = "Geometry" }
        HLSLINCLUDE
        #include "Common.hlsl"
        TEXTURE2D(_Grass); SAMPLER(sampler_Grass);
        TEXTURE2D(_Sand); SAMPLER(sampler_Sand);
        TEXTURE2D(_Dirt); SAMPLER(sampler_Dirt);
        CBUFFER_START(UnityPerMaterial)
        float4 _GrassTint;
        CBUFFER_END
        struct In { float3 positionOS : POSITION; float3 normalOS : NORMAL; half4 color : COLOR; };
        struct V { float4 positionCS : SV_POSITION; float3 positionWS : TEXCOORD0; half3 normalWS : TEXCOORD1; half4 color : COLOR; };
        V Make(In i)
        {
            V o;
            o.positionWS = TransformObjectToWorld(i.positionOS);
            o.positionCS = TransformWorldToHClip(o.positionWS);
            o.normalWS = TransformObjectToWorldNormal(i.normalOS);
            o.color = i.color;
            return o;
        }
        ENDHLSL

        Pass
        {
            Tags { "LightMode" = "UniversalForward" }
            HLSLPROGRAM
            #pragma vertex Make
            #pragma fragment frag
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE
            #pragma multi_compile _ _ADDITIONAL_LIGHTS
            #pragma multi_compile_fragment _ _SHADOWS_SOFT
            #pragma multi_compile_fragment _ _SCREEN_SPACE_OCCLUSION

            float Wobble(float2 p)
            {
                return sin(p.x * 2.7 + sin(p.y * 2.1)) * sin(p.y * 2.5 + sin(p.x * 1.9)) * 0.48
                    + sin(p.x * 6.9 + p.y * 4.3) * sin(p.y * 6.1 - p.x * 2.7) * 0.24
                    + sin(p.x * 14.3 - p.y * 11.7) * 0.08;
            }

            half4 frag(V i) : SV_Target
            {
                float2 p = i.positionWS.xz;
                float wobble = Wobble(p) * 0.20;
                half3 grass = SAMPLE_TEXTURE2D(_Grass, sampler_Grass, p * 0.25).rgb * _GrassTint.rgb * MeadowTint(p);
                half3 sand = SAMPLE_TEXTURE2D(_Sand, sampler_Sand, p * 0.20).rgb;

                /* Dual-scale painterly dirt blend so the path feels hand-painted with zero tiling repetition. */
                half3 dirtA = SAMPLE_TEXTURE2D(_Dirt, sampler_Dirt, p * 0.26).rgb;
                half3 dirtB = SAMPLE_TEXTURE2D(_Dirt, sampler_Dirt, p * 0.11 + float2(0.37, 0.61)).rgb;
                half3 dirt = lerp(dirtA, dirtA * (0.72 + dirtB * 0.56), 0.55);
                /* Subtle sunlit center warmth on wider dirt paths and camp ground. */
                float pathCenter = smoothstep(0.55, 0.95, i.color.g);
                dirt *= lerp(half3(0.92, 0.89, 0.84), half3(1.06, 1.03, 0.96), pathCenter);

                sand = lerp(sand, sand * half3(0.74, 0.68, 0.62), smoothstep(0.22, 0.02, i.positionWS.y + wobble * 0.25));

                /* Soft organic mossy transition from deep grass into golden ochre earth. */
                float path = i.color.g + wobble;
                half3 mossyEdge = lerp(grass * half3(0.74, 0.78, 0.60), dirt * half3(0.86, 0.84, 0.70), 0.45);
                half3 color = lerp(grass, mossyEdge, smoothstep(0.22, 0.44, path));
                color = lerp(color, dirt, smoothstep(0.36, 0.58, path));

                float beach = i.color.r + wobble;
                color = lerp(color, color * half3(1.08, 1.04, 0.82), smoothstep(0.28, 0.46, beach));
                color = lerp(color, sand, smoothstep(0.42, 0.56, beach));

                half3 n = normalize(i.normalWS);
                color = lerp(color, dirt * half3(0.82, 0.76, 0.72), smoothstep(0.74, 0.58, n.y) * (1 - i.color.r));
                return half4(Haze(Lit(color, i.positionWS, n, i.color.a * Corners(i.positionCS), 0, 0.02, 0), i.positionWS), 1);
            }
            ENDHLSL
        }
        Pass
        {
            Tags { "LightMode" = "ShadowCaster" }
            ColorMask 0
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Shadows.hlsl"
            float3 _LightDirection;
            float4 vert(In i) : SV_POSITION
            {
                return ApplyShadowClamping(TransformWorldToHClip(ApplyShadowBias(TransformObjectToWorld(i.positionOS), TransformObjectToWorldNormal(i.normalOS), _LightDirection)));
            }
            half4 frag() : SV_Target { return 0; }
            ENDHLSL
        }
        Pass
        {
            Tags { "LightMode" = "DepthOnly" }
            ColorMask R
            HLSLPROGRAM
            #pragma vertex Make
            #pragma fragment frag
            half4 frag(V i) : SV_Target { return i.positionCS.z; }
            ENDHLSL
        }
    }
}
