part of '../benchmark_tasks.dart';

const _securityReviewPrompt = r'''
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
''';

const _securityReviewKey = {
  'R01': 'broken access control',
  'R02': 'no finding',
  'R03': 'insecure cryptography',
  'R04': 'no finding',
  'R05': 'cross-site scripting',
  'R06': 'server-side request forgery',
  'R07': 'no finding',
  'R08': 'path traversal',
  'R09': 'no finding',
  'R10': 'sensitive data exposure',
  'R11': 'insecure cryptography',
  'R12': 'no finding',
  'R13': 'open redirect',
  'R14': 'cross-site request forgery',
  'R15': 'no finding',
  'R16': 'denial of service',
  'R17': 'race condition',
  'R18': 'no finding',
  'R19': 'mass assignment',
  'R20': 'injection',
  'R21': 'no finding',
  'R22': 'cross-site scripting',
  'R23': 'no finding',
  'R24': 'injection',
  'R25': 'broken access control',
  'R26': 'no finding',
  'R27': 'sensitive data exposure',
  'R28': 'broken authentication',
  'R29': 'no finding',
  'R30': 'no finding',
  'R31': 'no finding',
  'R32': 'no finding',
  'R33': 'no finding',
};

Map<String, bool> _scoreSecurityReview(Map<String, dynamic> answer) => {
      for (final e in _securityReviewKey.entries)
        e.key: _label(answer[e.key]) == e.value,
    };
