# WEAPON SKIN BENCHMARK — CS2 DESERT EAGLE

Design an original cosmetic skin for Valve’s CS2 Workshop Desert Eagle.
You choose the entire concept. A clean flat repaint, subtle
material changes, and an elaborate illustrated or iridescent wrap are all
valid. There is no assigned theme, palette, wear level, or complexity target.
Choose a design that looks intentional on the model from both sides.

Luma applies each recipe to the same Workshop mesh and studio lighting in the
local CS2 preview. The pistol points right. A slab-sided fixed barrel with a top rib
sits over the front of the frame, the slide with its rear serrations and
safety lever is behind and below it, the frame with its trigger guard and
accessory rail runs underneath, and the grip drops down at the rear with the
magazine's base plate showing at its bottom. The viewer provides orbit and
zoom.

STYLE RECIPE

- Give the skin a name of up to 72 characters. You may add a description
  of up to 240 characters.
- Include at least one entry in "materials". The available zones are
  "slide", "barrel" (the large fixed barrel block on top), "frame" (trigger
  guard, dust cover and rail), "grip" (the grip and its panels), "magazine"
  (only its base plate shows below the grip), and "trim" (hammer, trigger,
  safety, slide stop, sights and pins).
- Every property is optional. Use "#RRGGBB" for "color" and "emissive".
  Use numbers from 0 to 1 for "metalness", "roughness", "clearcoat", and
  "iridescence", and from 0 to 2 for "emissiveIntensity" (default 0.35).
  Missing zones keep their neutral finish. Missing color, metalness, or
  roughness keep that zone's base values.
- To illustrate a zone, set "art" to SVG elements as one JSON string
  (up to 30,000 characters). Supply only the contents of the SVG, such as
  paths, shapes, gradients, or patterns. Luma wraps these in a 1024 by 256
  SVG and paints them over the zone color. Use valid XML and escape quotes,
  backslashes and newlines for JSON. Use only artwork in that string.
  "trim" takes material properties only.
- Every painted zone is a rectangular side projection, clipped to the shape
  of the mesh. X runs left to right as seen from either side and Y runs from
  top to bottom. The canvases are stretched: the slide is about 9.3 by 1.9
  units, the barrel 6.8 by 1.8, the frame 10.9 by 2.5, the grip 4.4 by 4.0
  (so its art is squeezed four times as much vertically as horizontally) and
  the magazine 2.8 by 5.6, of which only the bottom strip is visible.

MESH EDITS (OPTIONAL)

You may also change the gun's shape with an optional "mesh" object. Leave it
out to paint Valve's mesh as it is. Edits are judged like the paint: they
should look deliberate and well fitted, not stuck on.

- Coordinates are the Workshop mesh's own units. +z points toward the
  muzzle, +y up, and +x toward the gun's far side: the initial view looks at
  the -x side, with the muzzle to the right.
- The Desert Eagle spans x -0.88 to 0.87, y -1.80 to 4.86 and z -1.50 (back
  of the grip) to 10.05 (muzzle). The bore runs along x -0.03, y 4.05 and
  leaves the barrel's front face at z 10.05. The slide's top is at y 4.86,
  the rail under the frame ends near z 9.4, and the grip runs from y 2.45
  down to y -1.6.
- "zones" changes whole zones: { "<zone>": { "hidden": true } } removes one,
  "scale": [x, y, z] (each 0.5 to 2) resizes it about its own center, and
  "offset": [x, y, z] moves it. A zone keeps its paint when it is moved or
  scaled.
- "parts" adds up to 48 parts. Each has a "shape", a "position" [x, y, z]
  for its center (on or near the gun), an optional "rotation" [x, y, z] in
  degrees, and a "material": either a zone name, to share that zone's
  finish and artwork, or its own properties ("color", "metalness",
  "roughness", "clearcoat", "iridescence", "emissive",
  "emissiveIntensity"). The shapes are:
  "box" with "size" [x, y, z];
  "cylinder" with "radius" (or "radiusTop" and "radiusBottom") and
  "length", along z;
  "sphere" with "radius";
  "torus" with "radius" and "tube", a ring around the z axis;
  "capsule" with "radius" and "length", along z;
  "lathe" with "profile", 2 to 64 [radius, along] points turned around the
  part's z axis (muzzle devices, bands, knobs);
  "extrude" with "path" (SVG path data whose x runs along z and whose y is
  up, both in mesh units around the part's position), "depth" (the
  thickness along x) and an optional "bevel".
  Sizes go up to the gun's length.

OUTPUT FORMAT

Reply with one complete HTML document beginning with <!DOCTYPE html> and
ending with </html>. The body contains a single application/json script with
id="weapon-skin". Luma reads that JSON and builds the interactive preview.
Do not include JavaScript, additional HTML content, geometry, external
resources, Markdown fences, or commentary. The following shows the format.
Invent your own name and design.

<!DOCTYPE html>
<html lang="en">
<head><meta charset="utf-8"><title>Weapon Skin</title></head>
<body>
<script type="application/json" id="weapon-skin">
{
  "name": "Example",
  "materials": {
    "slide": { "color": "#5e746f", "roughness": 0.52 },
    "grip": { "color": "#30373d" }
  }
}
</script>
</body>
</html>

Use valid JSON with no trailing commas. Anything outside the document
breaks it.
