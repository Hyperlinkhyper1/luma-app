# WEAPON SKIN BENCHMARK — AWP

Design an original cosmetic skin for the shared, Blender-made AWP-style
display model. You choose the entire concept. A clean flat repaint, subtle
material changes, and an elaborate illustrated or iridescent wrap are all
valid. There is no assigned theme, palette, wear level, or complexity target.
Choose a design that looks intentional on the model from both sides.

Luma applies your recipe to the same mesh and studio lighting for every entry.
The prop runs horizontally with a thumbhole-style stock on the left, a broad
fore-end and slim receiver in the middle, a long barrel on the right, and a
scope above. The viewer provides orbit and zoom.

STYLE RECIPE

- Give the skin a name of up to 72 characters. You may add a description
  of up to 240 characters.
- Include at least one entry in "materials". The available zones are
  "stock" (rear body and grip), "fore_end" (wide middle body),
  "receiver" (slim upper body), "scope", "barrel", "magazine", "trim"
  (pad, guards, mounts, and fittings), and "lens".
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
  "trim" and "lens" take material properties only.
- On the stock, fore-end, receiver, and magazine, the SVG is a rectangular
  side projection, clipped to the shape of the mesh. X runs left to right
  as seen from either side and Y runs from top to bottom. The stock includes
  a gap below its upper rail. The fore-end has the broadest continuous
  canvas. On the barrel and scope, X runs rear to front and Y wraps around
  the cylinder. Y=128 faces the initial view, Y=64 is on top, and Y=0 and
  Y=256 meet on the far side.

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
