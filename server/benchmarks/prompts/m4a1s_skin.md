# WEAPON SKIN BENCHMARK — CS2 M4A1-S

Design an original cosmetic skin for Valve’s CS2 Workshop M4A1-S.
You choose the entire concept. A clean flat repaint, subtle
material changes, and an elaborate illustrated or iridescent wrap are all
valid. There is no assigned theme, palette, wear level, or complexity target.
Choose a design that looks intentional on the model from both sides.

Luma applies each recipe to the same Workshop mesh and studio lighting in the
local CS2 preview. The rifle points right. A collapsible stock on a buffer tube is
on the left, then the pistol grip below the lower receiver, the upper
receiver with its carry handle, the magazine below, a ribbed round handguard,
the front sight tower and barrel, and a long cylindrical silencer on the
muzzle. The viewer provides orbit and zoom.

STYLE RECIPE

- Give the skin a name of up to 72 characters. You may add a description
  of up to 240 characters.
- Include at least one entry in "materials". The available zones are
  "stock" (stock and buffer tube), "grip" (pistol grip), "receiver" (upper
  and lower receiver with the carry handle), "handguard", "barrel" (front
  sight tower, gas block and exposed barrel), "silencer", "magazine", and
  "trim" (charging handle, selector, trigger, pins, sling swivels).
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
- On the stock, grip, receiver, handguard and magazine, the SVG is a
  rectangular side projection, clipped to the shape of the mesh. X runs left
  to right as seen from either side and Y runs from top to bottom. The
  canvases are stretched: the stock is about 11.3 by 4.8 units, the grip 4.7
  by 4.8, the receiver 10.4 by 7.0, the handguard 9.5 by 2.7 and the
  magazine 4.2 by 7.3. On the barrel and silencer, X runs rear to front and
  Y wraps around the cylinder. Y=128 faces the initial view, Y=64 is on top,
  and Y=0 and Y=256 meet on the far side. The silencer is about 7.9 units
  long and 0.9 across.

MESH EDITS (OPTIONAL)

You may also change the gun's shape with an optional "mesh" object. Leave it
out to paint Valve's mesh as it is. Edits are judged like the paint: they
should look deliberate and well fitted, not stuck on.

- Coordinates are the Workshop mesh's own units. +z points toward the
  muzzle, +y up, and +x toward the gun's far side: the initial view looks at
  the -x side, with the muzzle to the right.
- The M4A1-S spans x -1.88 to 1.14, y -3.92 to 7.85 and z -13.49 (butt) to
  32.85 (end of the silencer). The bore runs along x -0.31, y 4.58. The
  handguard covers z 7.9 to 17.4, the front sight tower stands at z 17.5,
  the silencer covers z 24.9 to 32.85, the carry handle tops out at y 7.85
  and the magazine hangs below z 4.1 to 8.3.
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
    "receiver": { "color": "#5e746f", "roughness": 0.52 },
    "stock": { "color": "#30373d" }
  }
}
</script>
</body>
</html>

Use valid JSON with no trailing commas. Anything outside the document
breaks it.
