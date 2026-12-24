# ASCII ANIMATION BENCHMARK

Make three animations out of ASCII characters:

1. Something Christmas themed.
2. A rollercoaster.
3. A beautiful golden hour view.

That is the whole brief. What happens in them, how they look and how they move
is up to you. Surprise us, and make each one as good as you can.

## The rules

- Everything in the picture is a printable ASCII character (codes 32 to 126)
  on a fixed monospaced grid. No Unicode blocks, box drawing, braille or emoji,
  and no shapes, images, gradients or effects behind or over the characters.
  Colour is allowed, for the characters and for one plain background.
- Each animation lasts 10 to 20 seconds, and all three last equally long. They
  play one after another by themselves, then start again. Small controls
  outside the picture let a viewer pick one and pause.
- Expose the whole sequence as `window.FILM` with `duration` (seconds, all
  three together), `time`, `play()`, `pause()` and `seek(seconds)`. `seek`
  draws the frame for that time before it returns, also while paused, and the
  same time always gives the same frame.
- Write it all yourself in plain HTML, CSS and JavaScript: no libraries, no
  external files and no existing ASCII art.

============================================================
OUTPUT FORMAT — READ CAREFULLY
============================================================

Reply with ONE complete, self-contained HTML document and nothing else.

- Start your reply with <!DOCTYPE html> and end it with </html>.
- No explanation, summary or notes before or after the document.
- No Markdown code fences.
- No additional files: all CSS and JavaScript go inline in this one page.
- Libraries may only be loaded from the public CDN URLs this prompt allows.
- The page must fill the browser window (no page scrollbars) and start on
  its own when opened. It is shown inside an app's embedded browser.

Your reply is saved byte for byte as the page, so anything outside the
document breaks it.
