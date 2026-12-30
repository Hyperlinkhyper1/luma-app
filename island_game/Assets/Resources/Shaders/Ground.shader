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
                return sin(p.x * 3.1 + sin(p.y * 2.3)) * sin(p.y * 2.9 + sin(p.x * 1.7)) * 0.5
                    + sin(p.x * 7.3 + p.y * 4.1) * sin(p.y * 6.7 - p.x * 2.2) * 0.22;
            }

            half4 frag(V i) : SV_Target
            {
                float2 p = i.positionWS.xz;
                float wobble = Wobble(p) * 0.16;
                half3 grass = SAMPLE_TEXTURE2D(_Grass, sampler_Grass, p * 0.25).rgb * _GrassTint.rgb;
                grass *= lerp(0.93, 1.07, saturate(sin(p.x * 0.21 + sin(p.y * 0.17) * 2) * 0.5 + 0.5));
                half3 sand = SAMPLE_TEXTURE2D(_Sand, sampler_Sand, p * 0.22).rgb;
                half3 dirt = SAMPLE_TEXTURE2D(_Dirt, sampler_Dirt, p * 0.3).rgb;
                sand = lerp(sand, sand * half3(0.78, 0.72, 0.68), smoothstep(0.2, 0.02, i.positionWS.y + wobble * 0.25));

                float path = i.color.g + wobble;
                half3 color = lerp(grass, grass * half3(0.72, 0.78, 0.66), smoothstep(0.32, 0.46, path));
                color = lerp(color, dirt, smoothstep(0.46, 0.5, path));
                float beach = i.color.r + wobble;
                color = lerp(color, color * half3(1.12, 1.1, 0.86), smoothstep(0.3, 0.44, beach));
                color = lerp(color, sand, smoothstep(0.47, 0.51, beach));
                half3 n = normalize(i.normalWS);
                color = lerp(color, dirt * half3(0.86, 0.8, 0.8), smoothstep(0.74, 0.6, n.y) * (1 - i.color.r));
                return half4(Haze(Lit(color, i.positionWS, n, i.color.a * Corners(i.positionCS), 0, 0.03), i.positionWS), 1);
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
