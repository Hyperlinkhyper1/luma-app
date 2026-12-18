# LUMA WEBSITE BENCHMARK — ONE BIG AD

Build the official website for luma, a real app. The whole site is one big
advertisement for it: a single page with a single idea, told at billboard
scale, that also gives a visitor all the information they need to decide.
Think of the best product ad you have ever stopped for, then let people
scroll into the facts.

Every model receives this same brief and the same facts. What is compared is
the idea, the design and the honesty.

## The one big ad

- The page opens on ONE enormous ad for luma that fills the whole first
  screen. One headline you write yourself, one image or scene you make
  yourself, one button. It must work as a poster: somebody who sees only this
  screen for three seconds should know the name luma, roughly what it is, and
  want it.
- Find a real concept. "All your apps in one" over a screenshot is a caption,
  not an idea. luma's mark is a pale crescent moon among small stars on a deep
  muted violet; moon, night, light and calm are there to use if your idea
  wants them.
- It moves. Give the ad a short opening animation of 3 to 6 seconds that ends
  in a composed, readable still, plus quiet life afterwards. The headline and
  button are visible within the first second, not held back for the reveal.
- It is the only ad. The rest of the page continues the same idea and the same
  visual world, calmer and denser with information. No second hero, no
  repeated billboard, no pop-ups, no sticky promo bar, no countdown, no
  newsletter box, no advertising for anyone else.

## Facts about luma

Use only these. You may rephrase and choose emphasis, but every item marked
with * must be findable on the page, and you may not add features, numbers,
reviews, awards, user counts, press quotes or security promises of your own.
If it is not here, it is not true.

- * luma is a local-first app for Windows, Linux and Android. Built-in tools
  and optional plugins share one clean interface.
- * Works fully offline with no account. An account is optional.
- * No ads and no analytics SDK in the app, and no selling of your data.
- * Built in:
  - Home: a dashboard of tiles with an overview and shortcuts
  - File Converter: audio, pictures, video, and tools such as an image
    editor, an audio editor and a collage maker
  - Finance: transactions, pots to set money aside, recurring costs, stocks,
    and bank statement import for ING and BUUT
  - Passwords: an encrypted vault on your device, with 2FA codes and an
    offline check against commonly leaked passwords
  - Notes
  - Assistant: AI chat with three modes, Aurora (fast), Nebula (smarter) and
    Pulsar (smartest), or your own API key from Anthropic, OpenAI, Mistral or
    Google
- * More than 50 optional plugins, installed one by one. Examples:
  - Productivity: Calendar, School, Recipe Book, Mind Map, Whiteboard, Mail,
    Mood Journal
  - Utility: Calculator, Card Wallet, QR Code Generator, File Viewer, Device
    Health, Transport Tracker, Plant Care
  - Games: Subway Builder, Airline Tycoon, Space Colony, City Planner,
    Minecraft Launcher
  - Creativity: Free Sketch
- * Sync between your own devices is optional, through the luma server or
  directly over your own Wi-Fi with no server. Synced feature data is
  encrypted on your device before it is uploaded.
- * AI chat is different, and the page must say so: messages sent to the
  built-in modes go through luma's server to an outside AI provider.
- * Plans, with prices per month:
  - Core, free: sync up to 3 features, 5 MB of sync storage, family of 4
  - Orbit, $4: sync up to 5 features, 15 MB of sync storage, family of 6,
    adds SFTP, Groceries List and the Coffee and Autumn themes
  - Nova, $8: sync everything, 30 MB of sync storage, family of 12, adds
    Assistant plan mode, deep research and picture creation, and everything
    in Orbit
- Dark and light lavender themes. English, Dutch, French, Spanish and Chinese.
- Download: https://github.com/Hyperlinkhyper1/luma-app/releases/latest

Always write the name in lowercase: luma, also at the start of a sentence.

## What follows the ad

Decide the order and the form, but a visitor must be able to find, in this
single page: what luma does, the built-in tools, the plugins, how privacy,
offline use and sync work, the three plans side by side, which devices it
runs on, answers to at least five real questions, and the download.

Include these working parts:

- A plugin browser holding at least 18 of the plugins named above, filtered
  by category and by a search box, with a designed empty result.
- A close look at the app: rebuild at least three luma screens in HTML, CSS or
  SVG (for example Home, Finance and Assistant) inside one app window with an
  icon rail on the left, and let the visitor switch between them by clicking
  the rail. Fill them with believable sample content, clearly sample. Show the
  interface, never a grey placeholder, and do not call it a screenshot.
- A dark/light switch that restyles the whole page, starting from the
  visitor's system preference.
- "Get luma" buttons that all lead to the download section, which offers
  Windows, Linux and Android and suggests the visitor's own. Links there go to
  the address above and open in a new tab.

Header links, anchors and every other control must do what they say. Leave out
anything that would be a dead link.

## Design

luma's own colours, as a starting point you may extend: background #17141F,
surface #1E1B28, border #2C2839, accent lavender #B49DF5, text #ECEAF4,
secondary text #A9A3BD; in light, background #F2F0F7, surface #FFFFFF, accent
#6847CC, text #1A1626. Draw the moon mark yourself as inline SVG.

Lavender on dark is also what every generic AI site looks like, so the palette
alone will not carry you. Earn the identity through the concept, the type, the
scale and the composition. Avoid a centred headline over a glow, rows of
identical icon cards, gradient text, glass panels and emoji as icons. Vary the
rhythm between sections and let the information be well set: the plans and the
facts deserve as much care as the poster.

Write short, plain, confident copy with some wit. No "seamless", "unleash",
"supercharge", "all-in-one solution" or "take control of". Never attack or
name competing products.

## Runtime and quality

- One self-contained HTML page with inline CSS and JavaScript, running with no
  network connection. No libraries, external fonts, images or other remote
  resources. Create all artwork in SVG, CSS or your own canvas or WebGL code.
- Semantic HTML with one main heading, landmarks, a skip link, visible focus,
  labelled controls and readable contrast in both themes. Fully usable by
  keyboard.
- Works at 1440, 1024, 768, 390 and 320 CSS pixels wide without horizontal
  scrolling. On a phone the ad is recomposed for portrait, not shrunk.
- With prefers-reduced-motion the ad shows its finished still at once. All
  content stays visible if an animation never runs.
- No requests, no tracking, no cookies, no stored personal data.

## Judging

The ad as an idea and an image 35%, design and typography of the whole page
25%, information that is complete and true to the facts above 20%, the working
parts 10%, responsiveness and accessibility 10%. An invented fact, a missing
required fact or a second ad costs more than a plain section does. Before
replying, check every claim on the page against the list, both themes, the
plugin filter, the app window, and the ad at 390 pixels wide.

============================================================
OUTPUT FORMAT — READ CAREFULLY
============================================================

Reply with ONE complete, self-contained HTML document and nothing else.

- Start your reply with <!DOCTYPE html> and end it with </html>.
- No explanation, summary or notes before or after the document.
- No Markdown code fences.
- No additional files: all CSS and JavaScript go inline in this one page.
- Libraries may only be loaded from the public CDN URLs this prompt allows.
- Use normal vertical document scrolling for the landing page, with no
  horizontal overflow. It must work when opened in an app's embedded browser.

Your reply is saved byte for byte as the page, so anything outside the
document breaks it.
