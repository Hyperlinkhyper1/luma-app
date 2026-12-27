#version 330
#extension GL_ARB_separate_shader_objects : require

#if defined(PER_FACE_LIGHTING) || !defined(NO_CARDINAL_LIGHTING)
#include <minecraft:light.glsl>
#endif
#include <minecraft:fog.glsl>
#include <minecraft:dynamictransforms.glsl>
#include <minecraft:projection.glsl>
#include <minecraft:sample_lightmap.glsl>

// The model, the same every frame.
layout(location = 0) in vec3 Position;
layout(location = 1) in vec2 UV0;
layout(location = 2) in vec3 Normal;
layout(location = 3) in ivec2 Part;
// Once per entity.
layout(location = 4) in vec4 Color;
layout(location = 5) in ivec2 UV1;
layout(location = 6) in ivec2 UV2;
layout(location = 7) in ivec2 FirstBone;
layout(location = 8) in vec4 Sprite;

// Where every part of every entity is: three rows of a matrix each.
uniform samplerBuffer Bones;

#ifndef NO_OVERLAY
uniform sampler2D Sampler1;
#endif

#ifndef EMISSIVE
uniform sampler2D Sampler2;
#endif

// What follows matches Minecraft's core/entity, whose fragment shader reads it.
layout(location = 0) out float sphericalVertexDistance;
layout(location = 1) out float cylindricalVertexDistance;

#ifdef PER_FACE_LIGHTING
layout(location = 2) out vec4 vertexPerFaceColorBack;
layout(location = 3) out vec4 vertexPerFaceColorFront;
#else
layout(location = 2) out vec4 vertexColor;
#endif

#ifndef EMISSIVE
layout(location = 4) out vec4 lightMapColor;
#endif

#ifndef NO_OVERLAY
layout(location = 5) out vec4 overlayColor;
#endif

layout(location = 6) out vec2 texCoord0;
#ifdef GLINT
layout(location = 7) out vec2 texCoordGlint;
#endif

// Layers of an entity lie exactly on each other, whichever pipeline draws them.
invariant gl_Position;

void main() {
    int bone = (FirstBone.x + Part.x) * 3;
    vec4 row0 = texelFetch(Bones, bone);
    vec4 row1 = texelFetch(Bones, bone + 1);
    vec4 row2 = texelFetch(Bones, bone + 2);
    vec4 corner = vec4(Position, 1.0);
    vec3 position = vec3(dot(row0, corner), dot(row1, corner), dot(row2, corner));

    // The inverse transpose, so a part stretched one way is still lit the right way.
    vec3 normal = vec3(
        dot(cross(row1.xyz, row2.xyz), Normal),
        dot(cross(row2.xyz, row0.xyz), Normal),
        dot(cross(row0.xyz, row1.xyz), Normal));
    normal *= dot(row0.xyz, cross(row1.xyz, row2.xyz)) < 0.0 ? -1.0 : 1.0;
    normal /= max(length(normal), 1.0e-20);

    vec2 uv = Sprite.xy + UV0 * Sprite.zw;

    gl_Position = ProjMat * ModelViewMat * vec4(position, 1.0);

    sphericalVertexDistance = fog_spherical_distance(position);
    cylindricalVertexDistance = fog_cylindrical_distance(position);

#ifdef PER_FACE_LIGHTING
    vec2 light = minecraft_compute_light(Light0_Direction, Light1_Direction, normal);
    vertexPerFaceColorBack = minecraft_mix_light_separate(-light, Color);
    vertexPerFaceColorFront = minecraft_mix_light_separate(light, Color);
#elif defined(NO_CARDINAL_LIGHTING)
    vertexColor = Color;
#else
    vertexColor = minecraft_mix_light(Light0_Direction, Light1_Direction, normal, Color);
#endif

#ifndef EMISSIVE
    lightMapColor = sample_lightmap(Sampler2, UV2);
#endif

#ifndef NO_OVERLAY
    overlayColor = texelFetch(Sampler1, UV1, 0);
#endif

    texCoord0 = uv;

#ifdef APPLY_TEXTURE_MATRIX
    texCoord0 = (TextureMat * vec4(uv, 0.0, 1.0)).xy;
#endif

#ifdef GLINT
    texCoordGlint = (TextureMat * vec4(uv, 0.0, 1.0)).xy;
#endif
}
