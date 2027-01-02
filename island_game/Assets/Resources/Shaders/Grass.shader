Shader "Heirloom/Grass"
{
    Properties
    {
        _Grass ("Ground grass", 2D) = "white" {}
        _GrassTint ("Grass tint", Color) = (1,1,1,1)
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "Opaque" "Queue" = "Geometry+1" }
        Cull Off

        Pass
        {
            Tags { "LightMode" = "UniversalForward" }
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE
            #pragma multi_compile _ _ADDITIONAL_LIGHTS
            #pragma multi_compile_fragment _ _SHADOWS_SOFT
            #pragma multi_compile_fragment _ _SCREEN_SPACE_OCCLUSION
            #include "Common.hlsl"

            TEXTURE2D(_Grass); SAMPLER(sampler_Grass);
            CBUFFER_START(UnityPerMaterial)
            float4 _GrassTint;
            CBUFFER_END

            struct In
            {
                float3 positionOS : POSITION;
                float3 normalOS : NORMAL;
                half4 color : COLOR;   /* r = warmth, g = shade, b = blade height (0..1), a = path-edge lushness */
                float2 uv : TEXCOORD0; /* u = across width, v = along height */
            };

            struct V
            {
                float4 positionCS : SV_POSITION;
                float3 positionWS : TEXCOORD0;
                half3 normalWS : TEXCOORD1;
                half4 color : COLOR;
                float2 uv : TEXCOORD2;
            };

            V vert(In i)
            {
                V o;
                float3 p = TransformObjectToWorld(i.positionOS);
                float h = i.uv.y;
                float bend = h * h;

                /* Broad sweeping painterly wind ripples across the meadow. */
                float t = _Time.y;
                float wave = sin(t * 1.45 + p.x * 0.34 + p.z * 0.24) * 0.65
                           + sin(t * 2.55 - p.x * 0.72 + p.z * 0.58) * 0.35;
                float windMag = (0.065 + _HWind.x * 0.085) * bend;
                p.x += (wave * 0.85 + 0.25) * windMag;
                p.z += (wave * 0.45 + 0.12) * windMag;
                p.y -= abs(wave) * windMag * 0.18;

                /* Gentle interactive parting around the player's feet. */
                if (_HPlayer.w > 0.01)
                {
                    float2 away = p.xz - _HPlayer.xz;
                    float dist = length(away);
                    float push = smoothstep(0.75, 0.12, dist) * bend;
                    if (push > 0.001)
                    {
                        float2 dir = away / max(dist, 0.001);
                        p.xz += dir * push * 0.24;
                        p.y -= push * 0.11;
                    }
                }

                o.positionWS = p;
                o.positionCS = TransformWorldToHClip(p);
                o.normalWS = TransformObjectToWorldNormal(i.normalOS);
                o.color = i.color;
                o.uv = i.uv;
                return o;
            }

            half4 frag(V i) : SV_Target
            {
                float2 p = i.positionWS.xz;
                float h = saturate(i.uv.y);

                /* Sample the exact same ground grass colour underneath so blades grow seamlessly out of the meadow. */
                half3 base = SAMPLE_TEXTURE2D(_Grass, sampler_Grass, p * 0.25).rgb * _GrassTint.rgb * MeadowTint(p);

                /* Deep lush root tone -> sunlit golden-olive painterly tips, with subtle per-clump variety. */
                half3 rootCol = base * lerp(half3(0.84, 0.90, 0.80), half3(0.98, 0.98, 0.90), i.color.g);
                half3 tipWarm = lerp(half3(1.12, 1.18, 0.84), half3(1.34, 1.30, 0.78), i.color.r);
                half3 tipCol = base * tipWarm;

                /* Soft midrib lightening along the center of each painterly blade. */
                half mid = 1.0 - abs(i.uv.x - 0.5) * 2.0;
                half3 albedo = lerp(rootCol, tipCol, smoothstep(0.05, 0.95, h));
                albedo *= lerp(0.94, 1.05, mid * h);

                /* Soft root occlusion grounds every tuft cleanly into the meadow without dark crushing. */
                half ao = lerp(0.68, 1.0, smoothstep(0.0, 0.68, h)) * lerp(0.84, 1.0, Corners(i.positionCS));
                half3 n = normalize(i.normalWS);
                half3 color = Lit(albedo, i.positionWS, n, ao, 0, 0.05, 0.30 * h);
                return half4(Haze(color, i.positionWS), 1);
            }
            ENDHLSL
        }
    }
}
