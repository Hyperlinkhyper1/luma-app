Shader "Heirloom/Toon"
{
    Properties
    {
        _MainTex ("Texture", 2D) = "white" {}
        _FaceTex ("Face", 2D) = "black" {}
        _Tint ("Tint", Color) = (1,1,1,1)
        _Glow ("Glow", Color) = (0,0,0,0)
        _FaceRect ("Face place", Vector) = (0,0,1,1)
        _Scale ("Tiles per metre", Float) = 1
        _Leaf ("Lit from both sides", Float) = 0
        _Gloss ("Gloss", Float) = 0
        _Rim ("Rim", Float) = 0.25
        _Sway ("Sway", Float) = 0
        _See ("See through", Float) = 0
        _Face ("Has a face", Float) = 0
        _Two ("Cull", Float) = 2
        _Sss ("Leaf glow", Float) = 0
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "Opaque" "Queue" = "Geometry" }
        Cull [_Two]

        HLSLINCLUDE
        #include "Common.hlsl"
        TEXTURE2D(_MainTex); SAMPLER(sampler_MainTex);
        TEXTURE2D(_FaceTex); SAMPLER(sampler_FaceTex);
        CBUFFER_START(UnityPerMaterial)
        float4 _MainTex_ST, _Tint, _Glow, _FaceRect;
        float _Scale, _Leaf, _Gloss, _Rim, _Sway, _See, _Face, _Two, _Sss;
        CBUFFER_END

        struct In { float3 positionOS : POSITION; float3 normalOS : NORMAL; half4 color : COLOR; float2 uv : TEXCOORD0; UNITY_VERTEX_INPUT_INSTANCE_ID };
        struct V
        {
            float4 positionCS : SV_POSITION;
            float3 positionWS : TEXCOORD0;
            half3 normalWS : TEXCOORD1;
            float3 positionOS : TEXCOORD2;
            half3 normalOS : TEXCOORD3;
            half4 color : COLOR;
            float2 uv : TEXCOORD4;
        };

        float3 World(In i)
        {
            float3 p = TransformObjectToWorld(i.positionOS);
            return _Sway > 0 ? Wind(p, _Sway, max(i.positionOS.y, 0)) : p;
        }
        ENDHLSL

        Pass
        {
            Tags { "LightMode" = "UniversalForward" }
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
                o.positionOS = i.positionOS;
                o.normalOS = i.normalOS;
                o.color = i.color;
                o.uv = i.uv * _Scale;
                return o;
            }

            half4 frag(V i, bool front : SV_IsFrontFace) : SV_Target
            {
                SeeThrough(i.positionWS, i.positionCS.xy, _See);
                half4 tex = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, i.uv);
                half3 albedo = tex.rgb * lerp(half3(1, 1, 1), i.color.rgb * _Tint.rgb, tex.a);
                if (_Face > 0.5)
                {
                    float2 uv = (i.positionOS.xy - _FaceRect.xy) / _FaceRect.zw + 0.5;
                    half4 face = SAMPLE_TEXTURE2D(_FaceTex, sampler_FaceTex, saturate(uv));
                    albedo = lerp(albedo, face.rgb, face.a * smoothstep(0.12, 0.3, i.normalOS.z));
                }
                half3 n = normalize(front || _Leaf > 0.5 ? i.normalWS : -i.normalWS);
                half3 color = Lit(albedo, i.positionWS, n, i.color.a * Corners(i.positionCS), _Gloss, _Rim, _Sss) + _Glow.rgb * albedo;
                return half4(Haze(color, i.positionWS), 1);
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
            float4 vert(In i) : SV_POSITION
            {
                UNITY_SETUP_INSTANCE_ID(i);
                float4 p = TransformWorldToHClip(ApplyShadowBias(World(i), TransformObjectToWorldNormal(i.normalOS), _LightDirection));
                return ApplyShadowClamping(p);
            }
            half4 frag() : SV_Target { return 0; }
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
            struct D { float4 positionCS : SV_POSITION; float3 positionWS : TEXCOORD0; };
            D vert(In i)
            {
                UNITY_SETUP_INSTANCE_ID(i);
                D o;
                o.positionWS = World(i);
                o.positionCS = TransformWorldToHClip(o.positionWS);
                return o;
            }
            half4 frag(D i) : SV_Target { SeeThrough(i.positionWS, i.positionCS.xy, _See); return i.positionCS.z; }
            ENDHLSL
        }
    }
}
