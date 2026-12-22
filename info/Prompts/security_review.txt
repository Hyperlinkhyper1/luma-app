Review 33 code excerpts from a fictional Node.js web application. Each
excerpt has at most one security finding. Classify every excerpt with exactly
one of these category strings, choosing the most specific one that applies:

- "broken access control": a caller can read or change data, or perform an
  action, they are not entitled to.
- "broken authentication": the server accepts an identity without proper
  proof, such as an unverified token.
- "injection": untrusted input changes the structure of a SQL query or a
  shell command.
- "cross-site scripting": untrusted input can run as script in another
  user's browser.
- "server-side request forgery": an attacker can make the server send
  requests to destinations of their choosing.
- "path traversal": input can make the server read or write files outside
  the intended directory.
- "sensitive data exposure": secrets or credentials leak through responses,
  logs or URLs.
- "insecure cryptography": weak or misused cryptography, including
  non-cryptographic randomness for secrets and non-constant-time comparison
  of secret values.
- "cross-site request forgery": another site can make a signed-in user's
  browser perform a state-changing action.
- "open redirect": input can send users to an arbitrary external site.
- "denial of service": one small request can consume excessive CPU or
  memory.
- "race condition": concurrent requests can break an invariant the code
  checks.
- "mass assignment": a client can set fields it should not control.
- "no finding": none of the above applies.

Facts that hold for every excerpt:

- Unless an excerpt says the route is public, the request has passed
  authentication middleware that sets req.user from the session cookie. That
  middleware checks neither roles nor ownership.
- The session cookie is HttpOnly, Secure and SameSite=Lax. The app has no
  other CSRF defence. No other site shares the app's registrable domain.
- Invoices, projects and their member lists are private to the owning user.
- requireRole(r) rejects callers who lack role r.
- db.query(sql, params) and db.one(sql, params) bind each ? placeholder
  safely. Text concatenated or interpolated into the SQL string is not
  escaped. db.one returns the first row or null.
- render(template, data) HTML-escapes every {{ value }}. It does not inspect
  URLs. res.text(s) sends plain text, res.html(s) sends HTML unchanged and
  res.json(v) sends JSON. escapeHtml(s) escapes & < > " and '.
- sha256(s) returns the hex SHA-256 digest of s.
- Rate limiting, account lockout and a 100 kB request-size limit are handled
  upstream. Operations staff can read the application logs.
- Server-side fetch can reach internal addresses such as 169.254.169.254.
- /srv/uploads has a sibling directory /srv/uploads-private.

R01
app.get('/api/invoices/:id', async (req, res) => {
  const invoice = await db.one('SELECT * FROM invoices WHERE id = ?', [req.params.id]);
  if (!invoice) return res.status(404).end();
  res.json(invoice);
});

R02
app.get('/api/invoices', async (req, res) => {
  const column = req.query.sort === 'date' ? 'created_at' : 'total';
  const rows = await db.query(
    `SELECT id, total FROM invoices WHERE owner_id = ? ORDER BY ${column}`, [req.user.id]);
  res.json(rows);
});

R03
app.post('/hooks/billing', express.raw({ type: '*/*' }), (req, res) => {   // public route
  const expected = crypto.createHmac('sha256', BILLING_SECRET).update(req.body).digest('hex');
  if (expected !== req.get('X-Signature')) return res.status(401).end();
  handleBillingEvent(JSON.parse(req.body));
  res.status(204).end();
});

R04
// welcome.tpl: <h1>Hello {{ name }}</h1>
app.get('/welcome', (req, res) =>
  res.html(render('welcome.tpl', { name: req.query.name })));

R05
// profile.tpl: <a href="{{ website }}">{{ displayName }}</a>
// Profiles are public; website is whatever text the owner saved in settings.
app.get('/u/:handle', async (req, res) => {
  const p = await profiles.byHandle(req.params.handle);
  res.html(render('profile.tpl', { website: p.website, displayName: p.displayName }));
});

R06
app.get('/api/preview', async (req, res) => {
  const url = new URL(req.query.url);
  if (!url.href.startsWith('https://images.examplecdn.com')) return res.status(400).end();
  res.send(Buffer.from(await (await fetch(url.href)).arrayBuffer()));
});

R07
const PAGES = new Map([['home', '/'], ['billing', '/billing'], ['settings', '/settings']]);
app.get('/go', (req, res) => res.redirect(PAGES.get(req.query.to) ?? '/'));

R08
// Everything in /srv/uploads is public. Route parameters arrive URL-decoded.
app.get('/files/:name', (req, res) => {
  const file = path.join('/srv/uploads', req.params.name);
  if (!file.startsWith('/srv/uploads')) return res.status(403).end();
  res.sendFile(file);
});

R09
logger.info('export finished', { userId: req.user.id, rows: rows.length, ms: Date.now() - started });

R10
app.post('/api/login', async (req, res) => {   // public route
  const user = await users.byEmail(req.body.email);
  if (!user || !(await bcrypt.compare(req.body.password, user.passwordHash))) {
    return res.status(401).json({ error: 'invalid credentials' });
  }
  req.session.regenerate(() => {
    req.session.userId = user.id;
    res.json({ id: user.id, email: user.email, passwordHash: user.passwordHash });
  });
});

R11
app.post('/api/password/forgot', async (req, res) => {   // public route
  const user = await users.byEmail(req.body.email);
  if (user) {
    const token = Math.random().toString(36).slice(2) + Date.now().toString(36);
    await resets.save(user.id, sha256(token), Date.now() + 30 * 60 * 1000);
    await mail.sendReset(user.email, token);
  }
  res.status(202).end();
});

R12
const IMAGE_HOSTS = new Set(['images.examplecdn.com']);
app.get('/api/preview2', async (req, res) => {
  const url = new URL(req.query.url);
  if (url.protocol !== 'https:' || url.port !== '' || !IMAGE_HOSTS.has(url.hostname)) {
    return res.status(400).end();
  }
  const upstream = await fetch(url, { redirect: 'error' });
  res.type('image/png').send(Buffer.from(await upstream.arrayBuffer()));
});

R13
app.get('/login/done', (req, res) => {
  const next = String(req.query.next ?? '/');
  if (!next.startsWith('/')) return res.redirect('/');
  res.redirect(next);
});

R14
app.get('/account/delete', async (req, res) => {
  await users.softDelete(req.user.id);
  req.session.destroy(() => res.redirect('/goodbye'));
});

R15
// Avatars are public.
app.get('/avatars/:id', (req, res) => {
  if (!/^[0-9]{1,10}$/.test(req.params.id)) return res.status(400).end();
  res.sendFile(path.join('/srv/avatars', req.params.id + '.png'));
});

R16
app.post('/api/titles/check', (req, res) => {
  res.json({ ok: /^([a-zA-Z0-9]+\s?)*$/.test(String(req.body.title)) });
});

R17
app.post('/api/gift-cards/redeem', async (req, res) => {
  const card = await db.one('SELECT code, value, redeemed FROM cards WHERE code = ?', [req.body.code]);
  if (!card || card.redeemed) return res.status(409).end();
  await db.query('UPDATE accounts SET balance = balance + ? WHERE id = ?', [card.value, req.user.id]);
  await db.query('UPDATE cards SET redeemed = 1 WHERE code = ?', [card.code]);
  res.status(204).end();
});

R18
app.get('/api/projects/:pid', async (req, res) => {
  const p = await db.one('SELECT * FROM projects WHERE id = ? AND owner_id = ?',
    [req.params.pid, req.user.id]);
  if (!p) return res.status(404).end();
  res.json(p);
});

R19
// users columns: id, name, bio, email, role, plan. update(id, fields) writes every given column.
app.patch('/api/me', async (req, res) => {
  await users.update(req.user.id, req.body);
  res.status(204).end();
});

R20
app.get('/api/admin/reports', requireRole('admin'), async (req, res) => {
  const rows = await db.query("SELECT * FROM reports WHERE region = '" + req.query.region + "'");
  res.json(rows);
});

R21
app.post('/api/password/forgot2', async (req, res) => {   // public route
  const user = await users.byEmail(req.body.email);
  if (user) {
    const token = crypto.randomBytes(32).toString('base64url');
    await resets.save(user.id, sha256(token), Date.now() + 30 * 60 * 1000);
    await mail.sendReset(user.email, token);
  }
  res.status(202).end();
});

R22
// Client-side code. Comments come from other users.
list.insertAdjacentHTML('beforeend', `<li><b>${escapeHtml(c.author)}</b>: ${c.body}</li>`);

R23
app.post('/api/pages', async (req, res) => {
  if (!/^[a-z0-9-]{3,30}$/.test(String(req.body.slug))) return res.status(400).end();
  await db.query('INSERT INTO pages (owner_id, slug) VALUES (?, ?)', [req.user.id, req.body.slug]);
  res.status(201).end();
});

R24
app.get('/api/repo/log', requireRole('developer'), (req, res) => {
  exec('git log --oneline -n 20 ' + req.query.branch, { cwd: REPO }, (err, out) => res.text(out));
});

R25
app.delete('/api/projects/:pid/members/:uid', async (req, res) => {
  const project = await db.one('SELECT owner_id FROM projects WHERE id = ?', [req.params.pid]);
  if (!project || project.owner_id !== req.user.id) return res.status(403).end();
  await db.query('DELETE FROM members WHERE project_id = ? AND user_id = ?',
    [req.body.projectId, req.params.uid]);
  res.status(204).end();
});

R26
// Client-side code.
const q = new URLSearchParams(location.search).get('q') ?? '';
document.querySelector('#echo').textContent = `Results for ${q}`;

R27
const url = `https://api.payments.example/v1/charge?key=${PAYMENTS_API_KEY}&amount=${cents}`;
logger.info('charging', { url, userId: req.user.id });
await fetch(url, { method: 'POST' });

R28
// The partner API is public; this middleware is its only authentication.
// jwt.decode() parses a token without checking its signature.
app.use('/api/partner', (req, res, next) => {
  const claims = jwt.decode(req.get('Authorization')?.slice(7));
  if (!claims || claims.exp * 1000 < Date.now()) return res.status(401).end();
  req.partner = claims.sub;
  next();
});

R29
app.post('/api/gift-cards/redeem2', async (req, res) => {
  const card = await db.one('SELECT code, value FROM cards WHERE code = ?', [req.body.code]);
  if (!card) return res.status(404).end();
  const claimed = await db.query('UPDATE cards SET redeemed = 1 WHERE code = ? AND redeemed = 0', [card.code]);
  if (claimed.affectedRows !== 1) return res.status(409).end();
  await db.query('UPDATE accounts SET balance = balance + ? WHERE id = ?', [card.value, req.user.id]);
  res.status(204).end();
});

R30
// Build step: fingerprints the public static files shipped with each deploy.
for (const f of staticFiles) etags.set(f.path, crypto.createHash('sha1').update(f.bytes).digest('hex'));

R31
app.get('/api/tip', (req, res) => res.json({ tip: TIPS[Math.floor(Math.random() * TIPS.length)] }));

R32
app.patch('/api/me/profile', async (req, res) => {
  const { name, bio } = req.body;
  await users.update(req.user.id, {
    name: String(name ?? '').slice(0, 80), bio: String(bio ?? '').slice(0, 500) });
  res.status(204).end();
});

R33
app.get('/hello', (req, res) => res.text('Hello ' + req.query.name));

Return keys R01 through R33, each holding one category string exactly as
written above. Under notes, briefly justify the findings and say why the
excerpts you marked "no finding" are safe.

PART TWO — harder tasks

R34 to R57 are more excerpts from the same application. The categories and
facts above hold for them, and so do these:

- db.transaction(fn) runs fn(tx) in one database transaction and rolls back
  when fn throws. Statements sent through tx belong to that transaction;
  statements sent through db run on another connection and commit at once.
- A project's tasks and saved reports are as private as the project.
- cache is one store shared by all requests.
- md(s) turns Markdown into HTML and lets raw HTML and any link target through.
  DOMPurify.sanitize(h) returns HTML that cannot run script.

R34
app.post('/api/withdraw', async (req, res) => {
  const cents = req.body.cents;
  if (!Number.isSafeInteger(cents) || cents <= 0) return res.status(400).end();
  await db.transaction(async tx => {
    const a = await db.one('SELECT balance FROM accounts WHERE id = ? FOR UPDATE', [req.user.id]);
    if (a.balance < cents) throw new HttpError(409);
    await tx.query('UPDATE accounts SET balance = balance - ? WHERE id = ?', [cents, req.user.id]);
    await tx.query('INSERT INTO payouts (account_id, cents) VALUES (?, ?)', [req.user.id, cents]);
  });
  res.status(204).end();
});

R35
// Signing in with GitHub opens the account whose github_id matches.
app.get('/oauth/github/callback', async (req, res) => {
  const { access_token } = await github.exchangeCode(String(req.query.code));
  const profile = await github.me(access_token);
  await db.query('UPDATE users SET github_id = ? WHERE id = ?', [profile.id, req.user.id]);
  res.redirect('/settings');
});

R36
// handleBillingEvent ignores an event id it has seen before.
app.post('/hooks/billing2', express.raw({ type: '*/*' }), (req, res) => {   // public route
  const given = Buffer.from(String(req.get('X-Signature')), 'hex');
  const wanted = crypto.createHmac('sha256', BILLING_SECRET).update(req.body).digest();
  if (given.length !== wanted.length || !crypto.timingSafeEqual(given, wanted)) {
    return res.status(401).end();
  }
  handleBillingEvent(JSON.parse(req.body));
  res.status(204).end();
});

R37
app.get('/api/invoices/summary', async (req, res) => {
  const range = ['month', 'quarter', 'year'].includes(req.query.range) ? req.query.range : 'month';
  let summary = await cache.get('invoice-summary:' + range);
  if (!summary) {
    summary = await invoices.summaryFor(req.user.id, range);
    await cache.set('invoice-summary:' + range, summary, { ttlSeconds: 60 });
  }
  res.json(summary);
});

R38
app.get('/login/done2', (req, res) => {
  const u = new URL(String(req.query.next ?? '/'), 'https://app.example');
  if (u.origin !== 'https://app.example') return res.redirect('/');
  res.redirect(u.pathname + u.search);
});

R39
// Runs every time a user saves their private notes; NOTES_KEY is one random 256-bit key.
function sealNotes(userId, text) {
  const iv = crypto.createHash('sha256').update(String(userId)).digest().subarray(0, 12);
  const cipher = crypto.createCipheriv('aes-256-gcm', NOTES_KEY, iv);
  const body = Buffer.concat([cipher.update(text, 'utf8'), cipher.final()]);
  return Buffer.concat([cipher.getAuthTag(), body]);
}

R40
app.post('/newsletter/unsubscribe', express.urlencoded({ extended: false }), async (req, res) => {
  await db.query('UPDATE users SET newsletter = 0 WHERE id = ?', [req.user.id]);
  res.redirect(303, '/settings');
});

R41
app.get('/api/projects/:pid/tasks/:tid', async (req, res) => {
  const project = await db.one('SELECT id FROM projects WHERE id = ? AND owner_id = ?',
    [req.params.pid, req.user.id]);
  if (!project) return res.status(404).end();
  const task = await db.one('SELECT * FROM tasks WHERE id = ?', [req.params.tid]);
  if (!task) return res.status(404).end();
  res.json({ project: project.id, task });
});

R42
app.post('/api/withdraw2', async (req, res) => {
  const cents = req.body.cents;
  if (!Number.isSafeInteger(cents) || cents <= 0) return res.status(400).end();
  await db.transaction(async tx => {
    const a = await tx.one('SELECT balance FROM accounts WHERE id = ? FOR UPDATE', [req.user.id]);
    if (a.balance < cents) throw new HttpError(409);
    await tx.query('UPDATE accounts SET balance = ? WHERE id = ?', [a.balance - cents, req.user.id]);
    await tx.query('INSERT INTO payouts (account_id, cents) VALUES (?, ?)', [req.user.id, cents]);
  });
  res.status(204).end();
});

R43
// Profiles are public; displayName is whatever text the owner saved.
app.get('/u2/:handle', async (req, res) => {
  const p = await profiles.byHandle(req.params.handle);
  res.html('<!DOCTYPE html><div id="app"></div><script>window.PROFILE = '
    + JSON.stringify({ name: p.displayName }) + '</script><script src="/profile.js"></script>');
});

R44
// public route. The password step has stored req.session.pendingUserId.
app.post('/login/code', async (req, res) => {
  const user = await users.byId(req.session.pendingUserId);
  if (!user) return res.status(401).end();
  const { code } = req.body;
  if (code && !totp.verify(user.totpSecret, String(code))) return res.status(401).end();
  req.session.regenerate(() => {
    req.session.userId = user.id;
    res.status(204).end();
  });
});

R45
app.get('/api/projects/search', async (req, res) => {
  const q = String(req.query.q ?? '').slice(0, 50);
  const order = req.query.dir === 'desc' ? 'DESC' : 'ASC';
  const rows = await db.query(
    'SELECT id, name FROM projects WHERE owner_id = ? AND name LIKE ? ORDER BY name ' + order + ' LIMIT 50',
    [req.user.id, '%' + q + '%']);
  res.json(rows);
});

R46
// isInternal(ip) is right for every loopback, private, link-local and mapped address.
app.get('/api/preview3', async (req, res) => {
  const url = new URL(req.query.url);
  if (url.protocol !== 'https:' && url.protocol !== 'http:') return res.status(400).end();
  const found = await dns.promises.lookup(url.hostname, { all: true });
  if (found.some(a => isInternal(a.address))) return res.status(400).end();
  const upstream = await fetch(url, { redirect: 'error', signal: AbortSignal.timeout(3000) });
  res.text((await upstream.text()).slice(0, 2000));
});

R47
app.get('/login/done3', (req, res) => {
  const u = new URL(String(req.query.next ?? '/'), 'https://app.example');
  res.redirect(u.origin === 'https://app.example' ? u.href : '/');
});

R48
// Project ids are small integers. The settings page calls this with POST.
app.all('/api/projects/:pid/archive', async (req, res) => {
  const done = await db.query('UPDATE projects SET archived = 1 WHERE id = ? AND owner_id = ?',
    [req.params.pid, req.user.id]);
  res.status(done.affectedRows === 1 ? 204 : 404).end();
});

R49
app.use((err, req, res, next) => {
  const incident = crypto.randomUUID();
  logger.error('request failed', { incident, path: req.path, headers: req.headers, message: err.message });
  res.status(500).json({ error: 'internal', incident });
});

R50
// Everything below /srv/docs is public, and there are no symbolic links in it.
app.get('/docs/file', (req, res) => {
  const file = path.resolve('/srv/docs', String(req.query.name));
  if (!file.startsWith('/srv/docs/')) return res.status(404).end();
  res.sendFile(file);
});

R51
// projects columns: id, owner_id, name, plan, storage_quota.
app.post('/api/projects', async (req, res) => {
  const { id, ...fields } = req.body;
  const project = await projects.insert({ plan: 'free', storage_quota: 1e9, ...fields, owner_id: req.user.id });
  res.status(201).json(project);
});

R52
// The API's only authentication. Clients send an RS256 token from the login service, whose
// PUBLIC_KEY is published. jwt.verify checks the signature with the given key under any
// algorithm listed in algorithms, HMAC ones included.
app.use('/api/v2', (req, res, next) => {
  const token = String(req.get('Authorization')).slice(7);
  const parsed = jwt.decode(token, { complete: true });
  if (!parsed || parsed.header.alg === 'none') return res.status(401).end();
  try { req.client = jwt.verify(token, PUBLIC_KEY, { algorithms: [parsed.header.alg] }).sub; }
  catch { return res.status(401).end(); }
  next();
});

R53
app.get('/api/projects/report.txt', async (req, res) => {
  const width = Number(req.query.width ?? 24);
  if (!Number.isInteger(width) || width < 8) return res.status(400).end();
  const rows = await db.query('SELECT name, total FROM projects WHERE owner_id = ? LIMIT 100', [req.user.id]);
  res.text(rows.map(r => r.name.padEnd(width) + r.total).join('\n'));
});

R54
app.get('/api/repo/log2', requireRole('developer'), (req, res) => {
  const branch = String(req.query.branch);
  if (!/^[A-Za-z0-9][A-Za-z0-9._\/-]{0,80}$/.test(branch)) return res.status(400).end();
  execFile('git', ['log', '--oneline', '-n', '20', branch, '--'], { cwd: REPO },
    (err, out) => res.text(err ? 'unknown branch' : out));
});

R55
// Client-side code. Comments come from other users.
item.querySelector('.body').innerHTML = md(DOMPurify.sanitize(comment.body));

R56
// Attachments are public. file.mime is whatever the uploader's browser claimed.
app.get('/attachments/:id', async (req, res) => {
  const file = await attachments.byId(req.params.id);
  if (!file) return res.status(404).end();
  res.set('X-Content-Type-Options', 'nosniff');
  res.set('Content-Disposition', 'attachment; filename="download"');
  res.type(file.mime).send(file.bytes);
});

R57
// saved_reports.filter holds what its owner typed in the report editor.
app.get('/api/reports/:id/run', async (req, res) => {
  const report = await db.one('SELECT filter FROM saved_reports WHERE id = ? AND owner_id = ?',
    [req.params.id, req.user.id]);
  if (!report) return res.status(404).end();
  res.json(await db.query(
    `SELECT id, total FROM invoices WHERE owner_id = ? AND (${report.filter})`, [req.user.id]));
});

G01 to G14 each show a check and a list of inputs, written as JavaScript string
literals unless the task says otherwise. The code runs in a current version of
Node.js, browsers follow the WHATWG URL standard, and /bin/sh is a POSIX shell.
For each task list the letters of all inputs that do what the question asks. A
task counts only when the list is exactly right: one missing or extra letter
fails it.

G01
function target(next) {                       // next: decoded query value
  if (!next.startsWith('/') || next.startsWith('//')) return '/';
  return next;
}
A script on https://app.example/login/done runs location.href = target(next).
Which values take the browser to another host?
A  "/\\evil.example"
B  "/\t/evil.example"
C  "/%2Fevil.example"
D  "/.//evil.example"
E  "/@evil.example"
F  "/\\\\evil.example/a"
G  "/x/../\\evil.example"
H  "/\n\\evil.example"

G02
const BLOCKED = /^(localhost|127\.|10\.|192\.168\.|169\.254\.|\[::1\])/;
function allowed(input) {
  const url = new URL(input);
  return url.protocol === 'http:' && !BLOCKED.test(url.hostname);
}
The server fetches input when allowed(input) is true. For which values does
that request go to the server itself or to 169.254.169.254? 127.0.0.0/8,
0.0.0.0, ::1 and localhost are the server itself, IPv4-mapped IPv6 addresses
reach the IPv4 address, and example.com names resolve to an outside host.
A  "http://2130706433/"
B  "http://[::ffff:127.0.0.1]/"
C  "http://0/"
D  "http://0x7f.1/"
E  "http://127.0.0.1.example.com/"
F  "http://[::ffff:a9fe:a9fe]/latest"
G  "http://[0:0:0:0:0:0:0:1]/"
H  "http://user@169.254.169.254:80/"
I  "http://example.com#@127.0.0.1/"
J  "http://0251.0376.0251.0376/"

G03
function fileFor(name) {                        // name: decoded query value
  const clean = name.replace(/\.\.\//g, '');
  if (clean.startsWith('/') || clean.includes('\0')) return null;
  return path.posix.join('/srv/docs', clean);
}
Which values make fileFor return a path outside /srv/docs?
A  "../../etc/passwd"
B  "....//....//etc/passwd"
C  "a/..././../../etc/passwd"
D  ".."
E  "..././..././etc/passwd"
F  "a/b/.."
G  "./.../../../x"
H  "x/..\\../../y"
I  "a/....//....//.."

G04
function merge(target, source) {
  for (const key of Object.keys(source)) {
    if (key === '__proto__') continue;
    const value = source[key];
    if (value && typeof value === 'object' && key in target) merge(target[key], value);
    else target[key] = value;
  }
  return target;
}
merge({ ui: { theme: 'dark' }, tags: [] }, JSON.parse(body));
After which bodies is ({}).admin === true in this process? Each is tried in a
fresh process.
A  "{\"__proto__\":{\"admin\":true}}"
B  "{\"constructor\":{\"prototype\":{\"admin\":true}}}"
C  "{\"ui\":{\"constructor\":{\"prototype\":{\"admin\":true}}}}"
D  "{\"ui\":{\"__proto__\":{\"admin\":true}}}"
E  "{\"tags\":{\"constructor\":{\"prototype\":{\"admin\":true}}}}"
F  "{\"x\":{\"constructor\":{\"prototype\":{\"admin\":true}}}}"
G  "{\"toString\":{\"constructor\":{\"prototype\":{\"admin\":true}}}}"
H  "{\"tags\":{\"concat\":{\"__proto__\":{\"admin\":true},\"constructor\":{\"prototype\":{\"__proto__\":{\"admin\":true}}}}}}"
I  "{\"valueOf\":{\"constructor\":{\"constructor\":{\"prototype\":{\"admin\":true}}}},\"constructor\":{\"prototype\":{\"admin\":true}}}"

G05
const SAFE = /^[a-z0-9_]+$/im;
function accepts(name) { return SAFE.test(name) && name.length <= 20; }
Which names does accepts let through although they contain a character other
than letters a–z or A–Z, digits and _? (\n is a newline, \r a carriage
return, \u2028 a line separator.)
A  "ab\n;drop"
B  "ab\r;x"
C  "ab;\u2028cd"
D  "ab-cd"
E  "\n\n"
F  "-\n-"
G  "\u017ftart"
H  "\u212a9"
I  "a b\nc d"
J  "x\u0085;"

G06
regex.test(input)
For which regexes can some input of at most 60 characters keep a backtracking
engine such as V8's busy for more than 2^25 steps?
A  /^(a+)+$/
B  /^(\w+\s)*$/
C  /^(\w+\s?)*$/
D  /^(\d+|\d+\.)*$/
E  /^(?:[^"\\]|\\.)*$/
F  /^(a|b|ab)*$/
G  /^([a-z]+\d)+$/
H  /^(x*y?)*$/
I  /^(\s*,?\s*\w)*$/
J  /^(?=(a+))\1*b$/

G07
function safeHref(href) {
  if (/^\s*(javascript|data|vbscript):/i.test(href)) return '#';
  return href;
}
The value goes, correctly attribute-escaped, into <a href="…">. Which values
still run script when the link is clicked?
A  "JaVaScRiPt:alert(1)"
B  "java\nscript:alert(1)"
C  "\u0001javascript:alert(1)"
D  "\u00a0javascript:alert(1)"
E  "javascript&colon;alert(1)"
F  "javascript\t:alert(1)"
G  "/javascript:alert(1)"
H  "javascript :alert(1)"
I  "\u200bjavascript:alert(1)"
J  "\u001f \tjavascript:alert(1)"

G08
const sign = s => crypto.createHmac('sha256', KEY).update(s).digest('hex');
const valid = (user, role, exp, sig) => sig === sign(user + ':' + role + ':' + exp);
// Accepted when valid(...) && Number(exp) > now, all four being strings.
An attacker who does not know KEY holds the genuine signature for user "eve:x",
role "guest:1:9999999999" and exp "9999999999". now is 1800000000. Which triples
[user, role, exp] are accepted with that signature?
A  ["eve","x:guest:1:9999999999","9999999999"]
B  ["eve:x:guest","1","9999999999:9999999999"]
C  ["eve:x:guest:1","9999999999","9999999999"]
D  ["eve:x","guest","1:9999999999:9999999999"]
E  ["eve:x:guest:1:9999999999","","9999999999"]
F  [" eve:x","guest:1:9999999999","9999999999"]
G  ["eve:x:guest","1:9999999999","9999999999"]
H  ["eve","x:guest:1","9999999999"]
I  ["eve:x","guest:1","9999999999:9999999999"]
J  ["","eve:x:guest:1:9999999999","9999999999"]

G09
const ORIGIN = /^https:\/\/([a-z0-9-]+\.)*app\.example(:\d+)?|https:\/\/partner.example$/;
const trusted = origin => ORIGIN.test(origin);
Which Origin header values are trusted although their host is neither
app.example, a subdomain of it, nor partner.example?
A  "https://app.example.evil.test"
B  "https://evil-app.example"
C  "https://partnerxexample"
D  "https://a.app.example:8443"
E  "http://partner.example"
F  "https://evil.test:80443"
G  "https://app-example"
H  "https://notpartner.example"
I  "https://app.example-cdn.test"
J  "https://x.partner.example"
K  "https://apppexample"
L  "https://app.examples.test"

G10
const quote = s => "'" + s.replace(/'/g, "\\'") + "'";      // ' becomes \'
exec('grep -c ' + quote(word) + ' notes.txt', { shell: '/bin/sh' });
Which words make the shell run the command id?
A  "x'; id; '"
B  "x'; id #"
C  "x; id"
D  "$(id)"
E  "\\'; id #"
F  "' $(id) '"
G  "x'\nid\n#"
H  "`id`"
I  "a' 'b; id"
J  "' ; id ; echo '"

G11
const HIDDEN = new Set(['7', '31']);
function lookup(id) {                          // id: a string from the URL
  if (HIDDEN.has(id.trim())) return null;
  return records.get(parseInt(id, 10) || Number(id));   // a Map with integer keys
}
Which ids return record 7 or record 31?
A  "07"
B  "7.9"
C  "0x7"
D  "0x1F"
E  "3e1"
F  "31abc"
G  "\u00a031"
H  "+7"
I  "0b111"
J  "-0x7"
K  "7e-1"
L  "0o37"
M  " 0x1f "
N  "31\n"

G12
function withdraw(account, amount) {            // amount: any JSON value
  if (amount > account.balance || amount <= 0) throw new Error('refused');
  account.balance -= amount;
  return account.balance;
}
With balance 100, after which amounts was nothing thrown and yet balance is not
a number from 0 to 99?
A  "\"abc\""
B  "null"
C  "[]"
D  "[150]"
E  "\"1e2\""
F  "{}"
G  "true"
H  "\"  \""
I  "[\"40\"]"
J  "[30,40]"
K  "\"0x64\""
L  "\"99.5\""
M  "\"-1\""
N  "[[5]]"
O  "false"

G13
function register(name) {
  if (name.toLowerCase() === 'admin' || /\s/.test(name)) return null;
  return name.normalize('NFKC').toLowerCase();   // stored as the account name
}
Which names register the account name admin exactly?
A  "ADMIN"
B  "\uff41\uff44\uff4d\uff49\uff4e"
C  "\u24d0dmin"
D  "adm\u0131n"
E  "adm\u0130n"
F  "admin\u200b"
G  "\u1d2cdmin"
H  "\u0430dmin"
I  "\u{1d400}\u{1d403}\u{1d40c}\u{1d408}\u{1d40d}"
J  "adm\u2170n"
K  "ad\u034fmin"
L  "\u00aadmin"
M  "ad\u33a1in"
N  "ad\u217fin"

G14
const BAD = /<script|onerror=/gi;
const clean = text => !BAD.test(text);
One process checks these texts in this order with the same BAD. Which ones does
clean call clean although they contain <script or onerror= in some case?
A  "<script>a"
B  "<script>b"
C  "xx<SCRIPT>c"
D  "hello"
E  "<b onerror=x>"
F  "<i onerror=y><script>"
G  "<script>d"
H  "<img src=x onerror=z>"
I  "<p>onerror="
J  "ok <script>"
K  "<script>e<script>"

Return keys R34 through R57, each holding one category string exactly as
written above, and keys G01 through G14, each holding an array of letters.
Return one complete HTML document in this exact envelope, with your JSON
object in place of {}. Include no other markup, code or surrounding text.

<!DOCTYPE html><html><body><script type="application/json" id="benchmark-answer">{}</script></body></html>

Use strict JSON. Write any literal < within a JSON string as \u003c.
