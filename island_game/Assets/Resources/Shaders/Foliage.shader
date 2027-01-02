Shader "Heirloom/Foliage"
{
    Properties
    {
        _MainTex ("Texture", 2D) = "white" {}
        _Tint ("Tint", Color) = (1,1,1,1)
        _Glow ("Glow", Color) = (0,0,0,0)
        _Scale ("Tiles per metre", Float) = 1
        _Leaf ("Lit from both sides", Float) = 1
        _Gloss ("Gloss", Float) = 0
        _Rim ("Rim", Float) = 0.14
        _Sway ("Sway", Float) = 0.025
        _See ("See through", Float) = 1
        _Two ("Cull", Float) = 0
        _Sss ("Leaf glow", Float) = 0.34
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "TransparentCutout" "Queue" = "AlphaTest" }
        Cull Off

        HLSLINCLUDE
        #include "Common.hlsl"
        TEXTURE2D(_MainTex); SAMPLER(sampler_MainTex);
        CBUFFER_START(UnityPerMaterial)
        float4 _MainTex_ST, _Tint, _Glow;
        float _Scale, _Leaf, _Gloss, _Rim, _Sway, _See, _Two, _Sss;
        CBUFFER_END

        struct In { float3 positionOS : POSITION; float3 normalOS : NORMAL; half4 color : COLOR; float2 uv : TEXCOORD0; UNITY_VERTEX_INPUT_INSTANCE_ID };
        struct V
        {
            float4 positionCS : SV_POSITION;
            float3 positionWS : TEXCOORD0;
            half3 normalWS : TEXCOORD1;
            half4 color : COLOR;
            float2 uv : TEXCOORD2;
        };

        float3 World(In i)
        {
            float3 p = TransformObjectToWorld(i.positionOS);
            if (_Sway > 0)
            {
                float flutter = sin(_Time.y * 2.4 + p.x * 2.3 + p.z * 1.9 + p.y * 1.7) * 0.018 * _Sway * 30;
                p = Wind(p, _Sway, max(i.positionOS.y, 0.25));
                p.y += flutter * max(i.positionOS.y, 0.2) * 0.35;
            }
            return p;
        }
        ENDHLSL

        Pass
        {
            Tags { "LightMode" = "UniversalForward" }
            AlphaToMask On
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_instancing
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE
            #pragma multi_compile _ _ADDITIONAL_LIGHTS
            #pragma multi_compile_fragment _ _SHADOWS_SOFT
            #pragma multi_compile_fragment _ _SCREEN_SPACE_OCCLUSION

            V vert(In i)
            {
                UNITY_SETUP_INSTANCE_ID(i);
                V o;
                o.positionWS = World(i);
                o.positionCS = TransformWorldToHClip(o.positionWS);
                o.normalWS = TransformObjectToWorldNormal(i.normalOS);
                o.color = i.color;
                o.uv = i.uv * _Scale;
                return o;
            }

            half4 frag(V i) : SV_Target
            {
                SeeThrough(i.positionWS, i.positionCS.xy, _See);
                half4 tex = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, i.uv);
                /* Crisp anti-aliased painterly scalloped leaf edges with 4x MSAA alpha-to-coverage. */
                half alpha = (tex.a - 0.42) / max(fwidth(tex.a), 0.0001) + 0.5;
                clip(alpha - 0.15);

                /* Gentle world-space warmth variation so trees feel hand-painted across the forest. */
                float dab = sin(i.positionWS.x * 0.7 + i.positionWS.y * 0.9) * cos(i.positionWS.z * 0.7 - i.positionWS.y * 0.6);
                half3 warmth = lerp(half3(0.92, 0.98, 0.96), half3(1.09, 1.04, 0.88), saturate(dab * 0.5 + 0.5));
                half3 albedo = tex.rgb * i.color.rgb * _Tint.rgb * warmth;
                half3 n = normalize(i.normalWS);
                half ao = i.color.a * lerp(0.7, 1.0, Corners(i.positionCS));
                half3 color = Lit(albedo, i.positionWS, n, ao, _Gloss, _Rim, _Sss) + _Glow.rgb * albedo;
                return half4(Haze(color, i.positionWS), saturate(alpha));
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
            #pragma multi_compile_instancing
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Shadows.hlsl"
            float3 _LightDirection;
            struct S { float4 positionCS : SV_POSITION; float2 uv : TEXCOORD0; };
            S vert(In i)
            {
                UNITY_SETUP_INSTANCE_ID(i);
                S o;
                float4 p = TransformWorldToHClip(ApplyShadowBias(World(i), TransformObjectToWorldNormal(i.normalOS), _LightDirection));
                o.positionCS = ApplyShadowClamping(p);
                o.uv = i.uv * _Scale;
                return o;
            }
            half4 frag(S i) : SV_Target
            {
                clip(SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, i.uv).a - 0.48);
                return 0;
            }
            ENDHLSL
        }

        Pass
        {
            Tags { "LightMode" = "DepthOnly" }
            ColorMask R
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_instancing
            struct D { float4 positionCS : SV_POSITION; float3 positionWS : TEXCOORD0; float2 uv : TEXCOORD1; };
            D vert(In i)
            {
                UNITY_SETUP_INSTANCE_ID(i);
                D o;
                o.positionWS = World(i);
                o.positionCS = TransformWorldToHClip(o.positionWS);
                o.uv = i.uv * _Scale;
                return o;
            }
            half4 frag(D i) : SV_Target
            {
                SeeThrough(i.positionWS, i.positionCS.xy, _See);
                clip(SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, i.uv).a - 0.46);
                return i.positionCS.z;
            }
            ENDHLSL
        }
    }
}
