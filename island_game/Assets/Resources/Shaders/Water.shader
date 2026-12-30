Shader "Heirloom/Water"
{
    Properties
    {
        _Shallow ("Shallow", Color) = (0.5,0.9,0.85,1)
        _Deep ("Deep", Color) = (0.13,0.56,0.74,1)
        _Shore ("Distance to land", 2D) = "white" {}
        _ShoreRect ("Shore place", Vector) = (0,0,0,0)
        _Speed ("Speed", Vector) = (0,0,0,0)
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "Transparent" "Queue" = "Transparent-10" }
        Pass
        {
            Tags { "LightMode" = "UniversalForward" }
            Blend SrcAlpha OneMinusSrcAlpha
            ZWrite Off
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE
            #pragma multi_compile_fragment _ _SHADOWS_SOFT
            #include "Common.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"
            TEXTURE2D(_Shore); SAMPLER(sampler_Shore);
            CBUFFER_START(UnityPerMaterial)
            float4 _Shallow, _Deep, _ShoreRect, _Speed;
            CBUFFER_END
            struct In { float3 positionOS : POSITION; };
            struct V { float4 positionCS : SV_POSITION; float3 positionWS : TEXCOORD0; float4 screen : TEXCOORD1; };

            V vert(In i)
            {
                V o;
                o.positionWS = TransformObjectToWorld(i.positionOS);
                o.positionCS = TransformWorldToHClip(o.positionWS);
                o.screen = ComputeScreenPos(o.positionCS);
                return o;
            }

            float2 Hash(float2 p)
            {
                p = float2(dot(p, float2(127.1, 311.7)), dot(p, float2(269.5, 183.3)));
                return frac(sin(p) * 43758.5453);
            }

            float Bump(float2 p)
            {
                float2 i = floor(p), f = frac(p);
                f = f * f * (3 - 2 * f);
                float4 h = float4(Hash(i).x, Hash(i + float2(1, 0)).x, Hash(i + float2(0, 1)).x, Hash(i + 1).x);
                return lerp(lerp(h.x, h.y, f.x), lerp(h.z, h.w, f.x), f.y);
            }

            /* How high the water stands: a few layers of soft waves that drift past each other. */
            float Waves(float2 p, float t)
            {
                p = float2(p.x * 0.82 + p.y * 0.57, p.y * 0.82 - p.x * 0.57);
                return Bump(p * float2(0.35, 0.7) + float2(t * 0.16, t * 0.1)) * 0.5
                    + Bump(p * float2(0.9, 1.7) - float2(t * 0.22, -t * 0.13)) * 0.3
                    + Bump(p * float2(2.3, 3.9) + float2(-t * 0.3, t * 0.26)) * 0.2;
            }

            half4 frag(V i) : SV_Target
            {
                float2 uv = i.screen.xy / i.screen.w;
                float scene = LinearEyeDepth(SampleSceneDepth(uv), _ZBufferParams);
                float depth = max(scene - i.screen.w, 0);
                float2 p = i.positionWS.xz + _Speed.xy * _Time.y;
                float t = _Time.y;

                float shore = 1;
                if (_ShoreRect.z > 0)
                    shore = SAMPLE_TEXTURE2D_LOD(_Shore, sampler_Shore, (i.positionWS.xz - _ShoreRect.xy) / _ShoreRect.zw + 0.5, 0).r;

                half3 color = lerp(_Shallow.rgb, _Deep.rgb, smoothstep(0.1, 0.85, max(shore, smoothstep(1.2, 9, depth) * 0.6)));
                float far = distance(i.positionWS, GetCameraPositionWS());
                float calm = saturate(1.15 - far / 90);
                const float e = 0.14;
                float h = Waves(p, t);
                float3 n = normalize(float3(h - Waves(p + float2(e, 0), t), e * lerp(5, 2.6, calm), h - Waves(p + float2(0, e), t)));
                float3 v = normalize(GetCameraPositionWS() - i.positionWS);
                color = lerp(color, _Deep.rgb * 0.9, smoothstep(0.55, 0.25, h) * 0.3 * calm);
                color = lerp(color, _Shallow.rgb * 1.05, smoothstep(0.55, 0.85, h) * 0.3 * calm);
                float mirror = pow(1 - saturate(dot(n, v)), 3);

                float lace = Bump(p * 1.7 + t * 0.12) * 0.6 + Bump(p * 5.3 - t * 0.2) * 0.4;
                float edge = depth * 1.5 + (lace - 0.5) * 0.24 + sin(t * 0.9 + p.x * 0.3) * 0.025;
                float foam = smoothstep(0.13, 0.03, edge) * 0.92;
                if (_ShoreRect.z > 0 && shore < 0.5)
                {
                    float roll = frac(shore * 5 + t * 0.12);
                    float broken = sin(p.x * 0.9 + p.y * 0.7 + t * 0.3) * 0.5 + 0.5;
                    foam = max(foam, smoothstep(0.09, 0.0, abs(roll - 0.5) + (lace - 0.5) * 0.09) * smoothstep(0.42, 0.1, shore) * smoothstep(0.25, 0.6, broken) * 0.75);
                }

                Light sun = GetMainLight(TransformWorldToShadowCoord(i.positionWS), i.positionWS, half4(1, 1, 1, 1));
                color *= _HSky.rgb * 0.62 + sun.color * lerp(0.35, 0.62, sun.shadowAttenuation);
                color = lerp(color, _HFog.rgb, mirror * 0.6 * (1 - foam));
                color = lerp(color, (_HSky.rgb * 0.35 + sun.color * 0.75) * lerp(0.72, 1, sun.shadowAttenuation), foam);
                float glint = pow(saturate(dot(n, normalize(sun.direction + v))), 260) * calm;
                color += sun.color * glint * 1.6 * (1 - foam);
                float alpha = saturate(lerp(0.55, 0.96, smoothstep(0.05, 1.8, depth)) + foam);
                return half4(Haze(color, i.positionWS), alpha);
            }
            ENDHLSL
        }
    }
}
