# WEAPON SKIN BENCHMARK — CS2 XM1014

Design an original cosmetic skin for Valve’s CS2 Workshop XM1014.
You choose the entire concept. A clean flat repaint, subtle
material changes, and an elaborate illustrated or iridescent wrap are all
valid. There is no assigned theme, palette, wear level, or complexity target.
Choose a design that looks intentional on the model from both sides.

Luma applies each recipe to the same Workshop mesh and studio lighting in the
local CS2 preview. The shotgun points right. A skeletal adjustable stock with a
cheek riser is on the left, then the pistol grip, the receiver with a top
rail, a fore-end around the tube magazine, and a long barrel with the tube
magazine running underneath it to a capped end near the muzzle. The viewer
provides orbit and zoom.

STYLE RECIPE

- Give the skin a name of up to 72 characters. You may add a description
  of up to 240 characters.
- Include at least one entry in "materials". The available zones are
  "stock" (stock, its arm and cheek riser), "grip", "receiver", "fore_end",
  "barrel", "magazine" (the tube magazine under the barrel and its cap), and
  "trim" (rail, sights, trigger, bolt handle, pins and clamps).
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
- On the stock, grip, receiver and fore-end, the SVG is a rectangular side
  projection, clipped to the shape of the mesh. X runs left to right as seen
  from either side and Y runs from top to bottom. The canvases are
  stretched: the stock is about 10.1 by 4.9 units, the grip 3.4 by 3.7, the
  receiver 9.0 by 4.0 and the fore-end 6.9 by 1.9. On the barrel and the
  tube magazine, X runs rear to front and Y wraps around the cylinder.
  Y=128 faces the initial view, Y=64 is on top, and Y=0 and Y=256 meet on
  the far side. The barrel canvas covers z 8.7 to 24.9; the magazine's covers
  z 15.6 to 24.9.

MESH EDITS (OPTIONAL)

You may also change the gun's shape with an optional "mesh" object. Leave it
out to paint Valve's mesh as it is. Edits are judged like the paint: they
should look deliberate and well fitted, not stuck on.

- Coordinates are the Workshop mesh's own units. +z points toward the
  muzzle, +y up, and +x toward the gun's far side: the initial view looks at
  the -x side, with the muzzle to the right.
- The XM1014 spans x -1.52 to 0.70, y -2.04 to 4.85 and z -10.44 (butt) to
  24.90 (muzzle). The bore runs along x 0, y 3.57 (barrel radius about 0.36)
  and the tube magazine along x 0, y 2.56 (radius about 0.52). The receiver
  covers z -0.3 to 8.7, the fore-end z 8.7 to 15.6, and the top rail sits at
  y 4.1 to 4.4 over z 3.9 to 8.6.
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
    "fore_end": { "color": "#5e746f", "roughness": 0.52 },
    "stock": { "color": "#30373d" }
  }
}
</script>
</body>
</html>

Use valid JSON with no trailing commas. Anything outside the document
breaks it.
