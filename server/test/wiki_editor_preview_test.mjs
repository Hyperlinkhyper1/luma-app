// The website editor draws a wiki page inside the admin dashboard, so text in
// a page must never become markup there: a script running in that frame has
// the operator's session. These run the editor's own renderer, cut out of
// lib/api.dart, over text written to break out of it.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';

const api = fs.readFileSync(new URL('../lib/api.dart', import.meta.url), 'utf8').replace(/\r\n/g, '\n');
const script = api.slice(api.indexOf("static const _wikiEditorJs = r'''"));
const renderer = script.slice(script.indexOf('function esc(s) {'), script.indexOf('var RE_LIST'));
const inline = new Function(`${renderer}; return inline;`)();

// Every tag in [html] with its attributes. The renderer only ever writes
// `<name key="value">`, and all other text is escaped, so anything else that
// starts with "<" means some text got into a tag.
function tagsOf(html) {
  const tags = [];
  const rest = html.replace(/<(\/?[a-z]+)((?: [a-z]+="[^"<>]*")*)>/g, (_, name, attrs) => {
    tags.push({
      name,
      attrs: Object.fromEntries([...attrs.matchAll(/ ([a-z]+)="([^"]*)"/g)].map(([, key, value]) => [key, value])),
    });
    return '';
  });
  assert.ok(!rest.includes('<'), `broken markup: ${html}`);
  return tags;
}

const allowed = { img: ['src', 'alt', 'style'], a: ['href'], code: [], strong: [], em: [] };

const hostile = [
  '![x" onerror="PROBE()" y="](/nope.png)',
  "![x' onerror='PROBE()' y='](/nope.png)",
  '![x](/nope.png"onerror="PROBE)',
  // A link that starts inside the alt text of the image before it.
  '![x[y](/nope.png) foo](onerror=PROBE;//)',
  // An image inside a link's address.
  '[a](x![b](onerror=PROBE;//)y)',
  '![`a" onerror="PROBE`](/nope.png)',
  '[a](/x"onmouseover="PROBE)',
  '[a `b](c) d` e](onclick=PROBE//)',
  '<img src=x onerror=PROBE()>',
  '\u00000\u0000![x](/a.png)\u00001\u0000',
];

for (const text of hostile) {
  test(`stays text: ${JSON.stringify(text)}`, () => {
    const html = inline(text);
    for (const { name, attrs } of tagsOf(html)) {
      if (name.startsWith('/')) continue;
      assert.ok(name in allowed, `unexpected <${name}> in ${html}`);
      assert.deepEqual(Object.keys(attrs).filter((key) => !allowed[name].includes(key)), [], html);
    }
    assert.ok(!html.includes('\u0000'), html);
    assert.ok(!html.includes('undefined'), html);
  });
}

test('only ordinary link schemes keep their target', () => {
  const href = (url) => tagsOf(inline(`[a](${url})`))[0].attrs.href;
  for (const url of ['/wiki/team', 'simply-cozy/crops', '#heading', '?q=a:b', 'https://example.com/a?b=1',
    'HTTP://example.com', 'mailto:a@example.com']) {
    assert.equal(href(url), url);
  }
  for (const url of ['javascript:PROBE', 'JaVaScRiPt:PROBE', '\u0001javascript:PROBE', 'data:text/html,x',
    'vbscript:x']) {
    assert.equal(href(url), '#', url);
  }
});

test('ordinary Markdown still renders', () => {
  assert.equal(inline('**bold** and *soft* and `a < b`'),
    '<strong>bold</strong> and <em>soft</em> and <code>a &lt; b</code>');
  assert.equal(inline('see [the **wiki**](/wiki) now'), 'see <a href="/wiki">the <strong>wiki</strong></a> now');
  assert.equal(inline('![A cat](/images/uploads/cat.png)'),
    '<img src="/admin/website/preview/public/images/uploads/cat.png" alt="A cat" style="max-width:100%">');
  assert.equal(inline('[![Logo](/logo.png)](https://example.com)'),
    '<a href="https://example.com"><img src="/admin/website/preview/public/logo.png" alt="Logo" style="max-width:100%"></a>');
  assert.equal(inline(`it's "fine"`), 'it&#39;s &quot;fine&quot;');
});

test('the preview frame runs no scripts of its own', () => {
  const frame = script.slice(script.indexOf('pv.srcdoc = '), script.indexOf('function blkEl'));
  assert.match(frame, /http-equiv="Content-Security-Policy" content="script-src \\'none\\'"/);
});
