#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:dynamictransforms.glsl>

uniform sampler2D Sampler0;

layout(location = 0) in vec2 texCoord0;
layout(location = 1) in vec4 vertexColor;
layout(location = 2) in float viewDistance;

layout(location = 0) out vec4 fragColor;

// ColorModulator is the colour of the night the far blocks fade into, and its
// alpha how far you can see in this weather. Light is stored halved, so a lantern
// can push a texture past its own brightness.
void main() {
    vec4 color = texture(Sampler0, texCoord0);
    if (color.a < 0.5) {
        discard;
    }
    vec3 lit = color.rgb * vertexColor.rgb * 2.0;
    float fog = smoothstep(FOG_START * ColorModulator.a, FOG_END * ColorModulator.a, viewDistance);
    fragColor = vec4(mix(lit, ColorModulator.rgb, fog), 1.0);
}
