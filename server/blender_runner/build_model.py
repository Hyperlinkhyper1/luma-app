"""Runs inside Blender: executes an AI-written script in an empty scene and
exports every mesh it made to one .glb. A script that ends with SCENE_MARKER
is a whole scene (the cathedral benchmark): its lights and cameras go along.

    blender -b --factory-startup --python build_model.py -- script.py out.glb
"""

import os
import sys
import traceback

import bpy

# A backstop, well above what the prompt asks for: the file has to download
# to a phone.
MAX_TRIANGLES = 1_500_000
# kBlenderSceneMarker in server/lib/asset_models.dart.
SCENE_MARKER = "# luma-export: scene"


def main(script, out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    with open(script, encoding="utf-8") as f:
        source = f.read()
    scene = source.rstrip().endswith(SCENE_MARKER)
    exec(compile(source, "script.py", "exec"), {"__name__": "__main__"})

    if bpy.context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    triangles = 0
    for item in depsgraph.object_instances:
        if item.object.type in {"MESH", "CURVE", "SURFACE", "FONT", "META"}:
            mesh = item.object.to_mesh()
            if mesh is not None:
                triangles += sum(len(p.vertices) - 2 for p in mesh.polygons)
                item.object.to_mesh_clear()
    if triangles == 0:
        raise RuntimeError("The script made no visible geometry in the scene.")
    if triangles > MAX_TRIANGLES:
        raise RuntimeError(
            f"The model has {triangles:,} triangles; stay under "
            f"{'1,000,000' if scene else '400,000'}."
        )
    bpy.ops.export_scene.gltf(
        filepath=out,
        export_format="GLB",
        export_apply=True,
        export_cameras=scene,
        export_lights=scene,
        # Watts become the plain intensities three.js viewers expect; real
        # candelas would burn the picture out.
        export_import_convert_lighting_mode="COMPAT",
    )


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :]
    try:
        main(*args)
    except BaseException:
        traceback.print_exc()
        sys.stdout.flush()
        sys.stderr.flush()
        # Blender would otherwise exit 0 after a failed script.
        os._exit(1)
