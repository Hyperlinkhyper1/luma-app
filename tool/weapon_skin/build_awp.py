"""Build the editable AWP-style display prop and export its benchmark mesh.

Run from anywhere with Blender 4.5 or newer:
    blender --background --python tool/weapon_skin/build_awp.py
"""

import math
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "benchmarks" / "weapon_skin" / "awp.blend"
EXPORT = ROOT / "server" / "benchmarks" / "weapon_skin" / "awp.glb"

# The prop uses arbitrary scene units. The bounds below define its texture maps.
ZONES = {
    "stock": (-2.62, -0.82, -0.56, 0.32),
    "fore_end": (-0.96, 1.40, -0.34, 0.33),
    "receiver": (-1.13, 1.20, -0.03, 0.45),
    "scope": (-1.55, 0.92, 0.0, 1.0),
    "barrel": (1.16, 3.19, 0.0, 1.0),
    "magazine": (-0.02, 0.63, -0.72, -0.13),
    "trim": None,
    "lens": None,
}

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
prop = bpy.data.collections.new("AWP display prop")
stage = bpy.data.collections.new("Blender preview")
scene.collection.children.link(prop)
scene.collection.children.link(stage)


def finish(name, color, metallic, roughness):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.diffuse_color = (*color, 1)
    surface = material.node_tree.nodes.get("Principled BSDF")
    surface.inputs["Base Color"].default_value = material.diffuse_color
    surface.inputs["Metallic"].default_value = metallic
    surface.inputs["Roughness"].default_value = roughness
    return material


materials = {
    "stock": finish("stock", (0.28, 0.31, 0.34), 0.06, 0.48),
    "fore_end": finish("fore_end", (0.28, 0.31, 0.34), 0.06, 0.48),
    "receiver": finish("receiver", (0.12, 0.14, 0.17), 0.58, 0.36),
    "scope": finish("scope", (0.095, 0.107, 0.13), 0.47, 0.33),
    "barrel": finish("barrel", (0.10, 0.12, 0.15), 0.62, 0.34),
    "magazine": finish("magazine", (0.13, 0.15, 0.18), 0.42, 0.43),
    "trim": finish("trim", (0.032, 0.041, 0.055), 0.24, 0.51),
    "lens": finish("lens", (0.026, 0.095, 0.13), 0.62, 0.14),
}


def mesh_object(name, vertices, faces, zone):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    edit = bmesh.new()
    edit.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(edit, faces=list(edit.faces))
    edit.to_mesh(mesh)
    edit.free()
    obj = bpy.data.objects.new(name, mesh)
    prop.objects.link(obj)
    obj.data.materials.append(materials[zone])
    return obj


def normalize(value, low, high):
    return min(1.0, max(0.0, (value - low) / (high - low)))


def map_uv(obj, zone, mode, center=(0, 0)):
    mesh = obj.data
    mesh.update()
    uv = mesh.uv_layers.new(name="Skin UV")
    points = mesh.vertices
    bounds = ZONES[zone]
    for face in mesh.polygons:
        back = face.normal.y > 0
        angles = []
        if mode == "wrap":
            for index in face.vertices:
                _, y, z = points[index].co
                angle = math.atan2(z - center[1], -(y - center[0]))
                angles.append((angle / math.tau + 0.5) % 1.0)
            if max(angles) - min(angles) > 0.5:
                angles = [angle + 1.0 if angle < 0.5 else angle for angle in angles]
        for corner, loop in enumerate(face.loop_indices):
            x, _, z = points[mesh.loops[loop].vertex_index].co
            if bounds is None:
                uv.data[loop].uv = (0.5, 0.5)
                continue
            left, right, bottom, top = bounds
            u = normalize(x, left, right)
            if mode == "wrap":
                uv.data[loop].uv = (u, angles[corner])
            else:
                uv.data[loop].uv = (
                    1 - u if back else u, normalize(z, bottom, top)
                )


def profile(name, shape, y, depth, zone, bevel=0.025):
    vertices = [(x, y + side * depth / 2, z) for side in (-1, 1) for x, z in shape]
    n = len(shape)
    faces = [tuple(range(n)), tuple(range(n, n * 2))]
    for i in range(n):
        next_i = (i + 1) % n
        faces.append((i, next_i, next_i + n, i + n))
    obj = mesh_object(name, vertices, faces, zone)
    if bevel:
        for face in obj.data.polygons:
            face.use_smooth = True
        modifier = obj.modifiers.new("Soft exterior edges", "BEVEL")
        modifier.width = bevel
        modifier.segments = 3
        modifier.affect = "EDGES"
        normals = obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
        normals.weight = 50
    # Keep the source editable while baking the bevels on export. The bevel
    # modifier interpolates the planar UVs at the outer edges.
    map_uv(obj, zone, "side")
    return obj


def slab(name, x0, x1, z0, z1, depth, zone, y=0, bevel=0.018):
    return profile(
        name, [(x0, z0), (x1, z0), (x1, z1), (x0, z1)], y, depth, zone, bevel
    )


def round_shell(name, rings, y, z, zone, sides=32):
    vertices = []
    for x, radius in rings:
        for i in range(sides):
            angle = i * math.tau / sides
            vertices.append((x, y + math.cos(angle) * radius, z + math.sin(angle) * radius))
    end = (len(rings) - 1) * sides
    faces = [tuple(range(sides)), tuple(range(end, end + sides))]
    for start in range(0, end, sides):
        for i in range(sides):
            a = start + i
            b = start + (i + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    obj = mesh_object(name, vertices, faces, zone)
    for face in list(obj.data.polygons)[2:]:
        face.use_smooth = True
    map_uv(obj, zone, "wrap", (y, z))
    return obj


profile("Stock upper shell", [
    (-2.53, 0.28), (-1.53, 0.29), (-1.16, 0.25), (-0.89, 0.08),
    (-1.05, -0.07), (-1.45, -0.04), (-1.89, -0.12), (-2.53, -0.14),
], 0, 0.40, "stock", 0.047)
profile("Stock lower brace", [
    (-2.55, -0.49), (-2.38, -0.50), (-1.93, -0.43), (-1.47, -0.37),
    (-1.30, -0.16), (-1.32, 0.01), (-1.48, 0.01), (-1.61, -0.25), (-2.19, -0.33),
    (-2.36, -0.21), (-2.52, -0.16),
], 0, 0.34, "stock", 0.043)
profile("Shoulder pad", [
    (-2.70, 0.29), (-2.53, 0.29), (-2.47, 0.18), (-2.49, -0.43),
    (-2.54, -0.54), (-2.67, -0.53), (-2.73, -0.42),
], 0, 0.43, "trim", 0.038)
profile("Cheek rest", [
    (-2.34, 0.25), (-2.27, 0.39), (-1.68, 0.39), (-1.51, 0.31), (-1.52, 0.25),
], 0, 0.36, "trim", 0.035)
profile("Grip", [
    (-1.12, 0.14), (-0.76, 0.11), (-0.74, -0.13), (-0.92, -0.55),
    (-1.26, -0.55), (-1.31, -0.48), (-1.17, -0.13),
], 0, 0.36, "stock", 0.046)

profile("Fore-end shell", [
    (-0.98, 0.27), (1.28, 0.27), (1.40, 0.18), (1.34, -0.02),
    (1.15, -0.15), (0.72, -0.20), (0.57, -0.33), (-0.16, -0.31),
    (-0.32, -0.20), (-0.74, -0.22), (-0.97, -0.12),
], 0, 0.46, "fore_end", 0.052)
profile("Receiver cover", [
    (-1.13, 0.20), (-0.97, 0.40), (0.91, 0.41), (1.19, 0.30),
    (1.13, 0.12), (0.75, 0.05), (-0.87, 0.07),
], 0, 0.34, "receiver", 0.035)
slab("Sight rail", -1.12, 0.96, 0.406, 0.468, 0.26, "trim")
for i in range(10):
    x = -1.07 + i * 0.213
    slab(f"Rail accent {i + 1:02}", x, x + 0.10, 0.455, 0.493, 0.28, "trim", bevel=0.01)
for side in (-1, 1):
    for i in range(3):
        x = 0.84 + i * 0.13
        profile(f"Fore-end accent {side} {i + 1}", [
            (x, 0.06), (x + 0.080, 0.06), (x + 0.038, 0.135), (x - 0.032, 0.135),
        ], side * 0.227, 0.024, "trim", 0.008)
    profile(f"Receiver inset {side}", [
        (-0.24, 0.266), (0.39, 0.266), (0.37, 0.349), (-0.21, 0.349),
    ], side * 0.169, 0.022, "trim", 0.008)

profile("Magazine shell", [
    (-0.01, -0.19), (0.64, -0.17), (0.58, -0.50), (0.48, -0.69),
    (0.07, -0.68), (0.00, -0.59),
], 0, 0.35, "magazine", 0.030)
slab("Magazine base accent", 0.04, 0.53, -0.71, -0.64, 0.38, "trim")
slab("Guard upper accent", -0.85, -0.20, -0.24, -0.19, 0.18, "trim")
profile("Guard lower accent", [
    (-0.88, -0.20), (-0.87, -0.37), (-0.63, -0.53), (-0.39, -0.51),
    (-0.22, -0.40), (-0.18, -0.23), (-0.25, -0.23), (-0.30, -0.36),
    (-0.42, -0.44), (-0.61, -0.46), (-0.80, -0.32), (-0.80, -0.20),
], 0, 0.16, "trim", 0.014)

round_shell("Barrel exterior", [
    (1.12, 0.106), (1.15, 0.119), (1.48, 0.119), (1.53, 0.088),
    (2.83, 0.067), (2.92, 0.085), (3.05, 0.085),
], 0, 0.22, "barrel")
round_shell("Front cap", [
    (2.96, 0.085), (2.99, 0.106), (3.15, 0.106), (3.19, 0.084),
], 0, 0.22, "barrel")
round_shell("Sealed face accent", [(3.185, 0.052), (3.192, 0.052)], 0, 0.22, "trim")

for x in (-0.74, 0.22):
    slab("Scope rest", x - 0.11, x + 0.11, 0.46, 0.65, 0.20, "trim", bevel=0.032)
    round_shell("Scope band", [
        (x - 0.135, 0.109), (x - 0.11, 0.136),
        (x + 0.11, 0.136), (x + 0.135, 0.109),
    ], 0, 0.72, "trim")
round_shell("Scope shell", [
    (-1.55, 0.147), (-1.52, 0.169), (-1.20, 0.169), (-1.08, 0.112),
    (0.35, 0.112), (0.59, 0.194), (0.87, 0.194), (0.92, 0.170),
], 0, 0.72, "scope", sides=40)
round_shell("Eyepiece glass", [(-1.554, 0.126), (-1.547, 0.137)], 0, 0.72, "lens")
round_shell("Front glass", [(0.918, 0.152), (0.928, 0.153)], 0, 0.72, "lens")
round_shell("Eyepiece accent", [(-1.48, 0.168), (-1.45, 0.177), (-1.36, 0.177),
                               (-1.33, 0.169)], 0, 0.72, "trim")
slab("Top dial", -0.39, -0.04, 0.79, 0.99, 0.27, "trim", bevel=0.060)
slab("Dial cover accent", -0.36, -0.07, 0.945, 1.015, 0.245, "scope", bevel=0.028)
slab("Side dial", -0.32, -0.11, 0.64, 0.80, 0.11, "trim", y=-0.13, bevel=0.033)


def aim(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def area(name, location, energy, size, color):
    light = bpy.data.lights.new(name, "AREA")
    light.energy = energy
    light.shape = "DISK"
    light.size = size
    light.color = color
    obj = bpy.data.objects.new(name, light)
    stage.objects.link(obj)
    obj.location = location
    aim(obj, (0, 0, 0))


camera_data = bpy.data.cameras.new("Studio camera")
camera = bpy.data.objects.new("Studio camera", camera_data)
stage.objects.link(camera)
camera.location = (2.0, -9.5, 2.1)
aim(camera, (0.19, 0, 0.13))
camera_data.type = "ORTHO"
camera_data.ortho_scale = 6.75
scene.camera = camera
area("Key", (-2, -4, 5), 750, 5, (1, 0.91, 0.80))
area("Fill", (2, -3, -0.6), 240, 4, (0.73, 0.83, 1))
area("Rim", (0, 3, 4), 1000, 5, (0.77, 0.87, 1))
scene.world = bpy.data.worlds.new("Studio")
scene.world.use_nodes = True
scene.world.node_tree.nodes.get("Background").inputs[0].default_value = (0.04, 0.05, 0.07, 1)
scene.render.resolution_x = 1200
scene.render.resolution_y = 750
scene.render.resolution_percentage = 100
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == "VIEW_3D":
            area.spaces.active.region_3d.view_perspective = "CAMERA"
            area.spaces.active.shading.color_type = "MATERIAL"
            area.spaces.active.overlay.show_overlays = False

SOURCE.parent.mkdir(parents=True, exist_ok=True)
EXPORT.parent.mkdir(parents=True, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)
for obj in prop.objects:
    obj.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=str(EXPORT),
    export_format="GLB",
    use_selection=True,
    export_apply=True,
    export_yup=True,
)
