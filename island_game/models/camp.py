"""The camp on the island, the way to it, and the things in the chest."""
from kit import *

ROPE = '#ead29f'


@model(False)
def dock(m):
    for i in range(23):
        m.box((m.r.uniform(-.025, .025), -4.05 + i * .372, .425 + m.r.uniform(-.006, .006)), (.96, .172, .035), 'wood', mix('#a67448', '#c89866', m.r.random()), .015, rot=(0, 0, m.r.uniform(-1.2, 1.2)))
    for s in (-1, 1):
        m.box((s * .7, 0, .345), (.07, 4.1, .06), 'wood', '#7d5236', .02)
        for i in range(4):
            y = -3.8 + i * 2.55
            m.lathe(soft([(0, -1.6), (.1, -1.6), (.095, .82), (0, .84)], .03), 'bark', '#d4b494', 14, at=(s * .98, y, 0))
            m.lathe(soft([(.096, .78), (.101, .8), (.09, .85), (0, .862)], .01), 'rings', '#f2dfc0', 14, at=(s * .98, y, 0))
            for k in range(3):
                m.ring((s * .98, y, .56 + k * .04), .104, .02, 'straw', ROPE, seg=18)
            if i < 3:
                m.tube([(s * .98, y + 2.55 * t, .66 - .22 * math.sin(math.pi * t)) for t in (0, .25, .5, .75, 1)], .02, 'straw', ROPE, seg=7)


@model(False)
def bridge(m):
    up = lambda x: .42 * (1 - (x / 2.95) ** 2)
    for i in range(17):
        x = -2.8 + i * .35
        m.box((x, m.r.uniform(-.02, .02), up(x) + .01), (.158, .84, .035), 'wood', mix('#a67448', '#c89866', m.r.random()), .015, rot=(0, math.degrees(math.atan(.84 * x / 2.95 ** 2)), 0))
    for s in (-1, 1):
        m.tube([(x, s * .66, up(x) - .09) for x in (-2.95, -1.5, 0, 1.5, 2.95)], .075, 'wood', '#7d5236', seg=10)
        for x in (-2.72, -.95, .95, 2.72):
            m.lathe(soft([(0, -.9), (.075, -.9), (.07, .72), (0, .745)], .02), 'bark', '#d4b494', 12, at=(x, s * .86, up(x)))
        rail = [(x, s * .86, up(x) + .62) for x in (-2.72, -1.8, -.95, 0, .95, 1.8, 2.72)]
        m.tube(rail, .045, 'wood', '#a67448', seg=10)
        m.tube([(x, y, z - .27) for x, y, z in rail], .03, 'wood', '#a67448', seg=8)
        for x in (-2.72, -.95, .95, 2.72):
            for k in range(2):
                m.ring((x, s * .86, up(x) + .58 + k * .035), .078, .017, 'straw', ROPE, seg=14)


# Rich storybook heritage palette: deep warm terracotta-trimmed forest-teal canvas, warm linen, and chestnut timber.
GREEN, CANVAS, TIMBER, DARK_WOOD = '#2f6c5d', '#f2e0be', '#8d5836', '#5a3624'


@model()
def tent(m):
    """Seen from outside. The way in is at the front, at y = -1.5."""
    w, e, h, f, b = 1.62, .62, 2.25, -1.42, 1.6
    n = 14
    for s in (-1, 1):
        for i in range(n):
            c = GREEN if i % 2 else CANVAS
            y0, y1 = f + (b - f) * i / n, f + (b - f) * (i + 1) / n
            def S(u, v, s=s, y0=y0, y1=y1):
                y = y0 + (y1 - y0) * u
                sag = .075 * math.sin(math.pi * v) + .02 * math.sin((y - f) / (b - f) * math.pi * 6)
                return (s * (w * v + .02), y, h - (h - e) * v - sag)
            m.skin(S, (0, 1) if s < 0 else (1, 0), (0, 1), 'cloth', c, nu=3, nv=14, angle=180)
            def W(u, v, s=s, y0=y0, y1=y1):
                y = y0 + (y1 - y0) * u
                return (s * (w + .02 + .12 * v + .015 * math.sin(y * 9) * v), y, e * (1 - v) + .01)
            m.skin(W, (0, 1) if s < 0 else (1, 0), (0, 1), 'cloth', mix(c, '#ffffff', .04), nu=3, nv=5, angle=180)
            m.plate([(-.108, 0), (-.095, -.09), (-.05, -.135), (.05, -.135), (.095, -.09), (.108, 0)], .02, 'cloth', '#b84b36' if i % 2 else c, .006, at=(s * (w + .05), (y0 + y1) / 2, e + .03), rot=(0, 0, 90))
    m.plate([(-w - .13, 0), (w + .13, 0), (w, e), (0, h), (-w, e)], .04, 'cloth', CANVAS, .01, at=(0, b - .02, 0))
    # The front: two panels, and between them an opening with the warm golden glow of the lantern inside.
    def I(u, v):
        x, z = (u - .5) * 2, v * 1.9
        half = np.interp(z, [0, 1.12, 1.9], [1.0, .84, .02])
        return (x * half, f + .1 + .34 * math.cos(x * math.pi / 2) ** .5, z)
    def warm(p):
        d = math.hypot(p[0] / .85, (p[2] - .55) / 1.15)
        return mix('#f0b566', '#331e26', min(1, d) ** 1.25)
    m.skin(I, (0, 1), (0, 1), 'glow', nu=30, nv=30, angle=180, ao=1, paint=warm)
    for s in (-1, 1):
        for q in ([(w + .12, 0), (w, e), (.78, 1.12), (.95, 0)], [(w, e), (0, h), (0, 1.88), (.78, 1.12)]):
            q = [(s * x, z) for x, z in q]
            m.plate(q[::-1] if s > 0 else q, .03, 'cloth', CANVAS, .004, at=(0, f, 0))
        # The door cloth, rolled aside and tied with warm rope.
        m.tube([(s * .1, f - .05, 1.84), (s * .62, f - .09, 1.18), (s * .86, f - .1, .72), (s * .98, f - .1, .03)], [.03, .1, .075, .12], 'cloth', GREEN, seg=14, angle=180)
        m.ring((s * .86, f - .1, .72), .082, .016, 'straw', ROPE, rot=(0, s * 12, 0))
        # Warm timber front gable trim boards framing the roof overhang.
        m.box((s * .83, f - .035, 1.48), (1.14, .042, .052), 'wood', DARK_WOOD, .015, rot=(0, s * 45.2, 0))
        for y in (f + .05, b - .05):
            o = -1 if y < 0 else 1
            m.tube([(s * w, y, e), (s * 2.35, y + o * .5, .04)], .014, 'straw', ROPE, seg=6)
            m.tube([(s * 2.31, y + o * .47, -.05), (s * 2.42, y + o * .56, .16)], .028, 'wood', TIMBER, seg=8)
    # Sturdy timber ridge & finials, plus a cozy wall lantern hanging left of the doorway.
    for y in (f - .06, b + .04):
        m.tube([(0, y, h - .14), (0, y, h + .22)], .046, 'wood', DARK_WOOD, seg=10)
        m.ball((0, y, h + .25), .062, 'wood', TIMBER, 12)
    m.tube([(0, f - .2, h + .02), (0, b + .14, h + .02)], .044, 'wood', DARK_WOOD, seg=10)
    # Charming wrought-iron wall lantern hanging beside the entrance.
    lx, ly, lz = -1.06, f - .15, 1.06
    m.tube([(-1.02, f - .02, lz + .14), (lx, ly, lz + .14), (lx, ly, lz + .06)], .014, 'metal', '#2a3338', seg=6)
    m.lathe(soft([(0, 0), (.07, 0), (.085, .14), (.065, .16), (0, .18)], .006), 'glow', '#ffd478', 8, at=(lx, ly, lz - .10), ao=1)
    m.lathe(soft([(0, 0), (.095, 0), (.05, .05), (0, .06)], .005), 'metal', '#2a3338', 8, at=(lx, ly, lz + .05))
    m.lathe(soft([(0, 0), (.085, 0), (.085, .02), (0, .02)], .004), 'metal', '#2a3338', 8, at=(lx, ly, lz - .12))
    # Festive storybook bunting flags along the eaves.
    for i in range(9):
        t = (i + .5) / 9
        x, z = (t - .5) * 3.1, h - .1 - abs(t - .5) * 2 * 1.5 - .12 * math.sin(math.pi * abs(t - .5) * 2)
        m.plate([(-.07, 0), (0, -.15), (.07, 0)], .008, 'cloth', ['#cf563c', '#ebb244', '#468778'][i % 3], .002, at=(x, f - .12, z))
    # Cozy timber threshold step and hand-laid rounded warm sandstone flagstones leading out onto the dirt path!
    m.box((0, f - .22, .022), (.76, .16, .024), 'wood', TIMBER, .018)
    m.box((0, f - .06, .036), (.74, .12, .022), 'wood', '#a36b42', .016)
    stones = [
        (-.43, f - .52, .20, .11, '#cbb188', 2), (.00, f - .52, .20, .11, '#bfa176', -2), (.43, f - .51, .19, .11, '#d2ba92', 3),
        (-.26, f - .78, .22, .11, '#bca076', -3), (.22, f - .79, .23, .11, '#ceb68c', 3),
        (-.45, f - 1.04, .18, .10, '#cab086', 2), (-.01, f - 1.05, .21, .10, '#ba9c72', -1), (.42, f - 1.03, .17, .10, '#d0b68e', -3),
    ]
    for sx, sy, sw, sd, sc, sr in stones:
        m.box((sx, sy, .013), (sw, sd, .024), 'stone', sc, .042, 3, rot=(0, 0, sr))


@model(False)
def tent_room(m):
    """Inside the tent. Its front is left out, like that of every room."""
    w, d, h = 2.7, 2.1, 2.0
    m.box((0, 0, -.08), (w, d, .08), 'floor', '#bc8a58', .001, 1, grain=1)
    def cloth(at, half, turn, top):
        with m.at(at, (0, 0, turn)):
            n = round(half * 2 / .36)
            for i in range(n):
                c = GREEN if i % 2 else CANVAS
                x0, x1 = -half + 2 * half * i / n, -half + 2 * half * (i + 1) / n
                def S(u, v, x0=x0, x1=x1):
                    x = x0 + (x1 - x0) * u
                    return (x, -.05 * math.sin(math.pi * u) - .03 * math.sin(math.pi * v), v * top(x))
                m.skin(S, (0, 1), (0, 1), 'cloth', c, nu=5, nv=14, angle=180)
    cloth((0, d, 0), w, 0, lambda x: h + (1 - abs(x) / w) * 1.05)
    cloth((-w, 0, 0), d, 90, lambda x: h)
    cloth((w, 0, 0), d, -90, lambda x: h)
    for s in (-1, 1):
        m.tube([(s * w, -d + .06, h), (s * w, d, h)], .05, 'wood', TIMBER)
        m.tube([(s * w, d - .06, h), (0, d - .06, h + 1.07)], .05, 'wood', TIMBER)
        for y in (-d + .06, d - .06):
            m.tube([(s * (w - .03), y, 0), (s * (w - .03), y, h + .05)], .055, 'wood', TIMBER)
        m.box((s * (w + .06), 0, h / 2), (.03, d, h / 2 + .03), 'night', r=.004, seg=1, ao=1)
        for z in (.35, h - .1):
            for k in range(2):
                m.ring((s * (w - .03), d - .06, z + k * .05), .06, .016, 'straw', ROPE, seg=14)
    m.tube([(0, d - .08, 0), (0, d - .08, h + 1.15)], .06, 'wood', TIMBER)
    m.box((0, -d - .02, -.1), (w + .1, .02, .098), 'night', r=.002, seg=1, ao=1)
    # Lights on a string along the back.
    pts = [(-w + .1 + i * (2 * w - .2) / 8, d - .16, h - .02 - .16 * abs(math.sin(math.pi * i / 2.0 + .001)) + (.0)) for i in range(9)]
    m.tube(pts, .008, 'matte', '#4c3a30', seg=5)
    for p in pts[1:-1]:
        m.ball((p[0], p[1] - .01, p[2] - .05), (.032, .032, .045), 'glow', '#ffdc8a', 12, ao=1)


@model()
def chest(m):
    w, d, h = .44, .28, .36
    for s in (-1, 1):
        for i in range(3):
            z = .075 + i * .115
            m.box((0, s * (d - .015), z), (w - .01, .018, .054), 'wood', mix('#8e5430', '#a86a40', i % 2), .01)
            m.box((s * (w - .015), 0, z), (.018, d - .02, .054), 'wood', mix('#8e5430', '#a86a40', i % 2), .01)
        for e in (-1, 1):
            m.box((s * (w - .005), e * (d - .005), h / 2), (.045, .045, h / 2), 'metal', '#d49e42', .012)
        m.box((s * .2, 0, .19), (.028, d + .012, .182), 'metal', '#d49e42', .008)
        m.ring((s * (w + .02), 0, .2), .055, .012, 'metal', '#ebb84e', rot=(90, 0, 90), seg=18)
        m.box((0, s * (d - .01), h - .012), (w, .025, .02), 'metal', '#d49e42', .008)
    m.box((0, 0, .03), (w - .02, d - .02, .02), 'wood', '#5c3424', .004, 1)
    m.box((0, 0, .27), (w - .05, d - .05, .015), 'cloth', '#9e3b34', .012, 2)


@model(False)
def chest_lid(m):
    """Turns about its back edge, which is where it starts from."""
    w, d = .44, .28
    for i in range(9):
        a = math.pi * (i + .5) / 9
        m.box((0, -d + math.cos(a) * (d - .02), math.sin(a) * .2), (w - .01, .053, .016), 'wood', mix('#8e5430', '#a86a40', i % 2), .008, rot=(math.degrees(math.atan2(-math.cos(a) * .2, math.sin(a) * d)) * 1, 0, 0))
    for x, t in ((-w + .02, .04), (w - .02, .04), (-.2, .028), (.2, .028)):
        arc = [(x, -d + math.cos(math.pi * i / 14) * (d + .008), math.sin(math.pi * i / 14) * .222) for i in range(15)]
        for a, b in zip(arc, arc[1:]):
            mid = [(a[k] + b[k]) / 2 for k in range(3)]
            m.box(mid, (t, math.dist(a, b) / 2 + .004, .009), 'metal', '#d49e42', .003, 1, rot=(math.degrees(math.atan2(b[2] - a[2], b[1] - a[1])), 0, 0))
    for s in (-1, 1):
        m.plate([(-d + .01, 0), (d - .01, 0)] + [(math.cos(math.pi * i / 12) * (d - .02), math.sin(math.pi * i / 12) * .195) for i in range(1, 12)], .025, 'wood', '#8e5430', .004, at=(s * (w - .025), -d, 0), rot=(0, 0, 90))
    m.box((0, -2 * d - .005, -.02), (.06, .016, .075), 'metal', '#ebb84e', .014)
    m.ball((0, -2 * d - .022, -.03), (.014, .008, .014), 'matte', '#3d281e', 10)


@model()
def campfire(m):
    for i in range(10):
        a = TAU * i / 10
        m.rock((math.cos(a) * .43, math.sin(a) * .43, .075), (.13, .115, .1), 'stone', mix('#9e958a', '#c9beae', m.r.random()), 20 + i, 9, 2, rot=(0, 0, i * 40))
    m.lathe([(.4, .012), (.2, .03), (0, .035)], 'matte', '#3c3234', 20)
    for i in range(5):
        a = TAU * i / 5 + .3
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * .3, s * .3, .05), (-c * .02, -s * .02, .33)], [.05, .042], 'bark', '#927260', seg=9)
        m.ball((c * .15, s * .15, .06), .038, 'glow', '#ff7028', 8, ao=1)


@model(False)
def flame(m):
    for k, (r, h, c) in enumerate(((.17, .62, '#ff7224'), (.12, .46, '#ffa834'), (.07, .3, '#fff09a'))):
        for i in range(3 if k < 2 else 1):
            a = TAU * i / 3 + k
            o = .06 * (k < 2)
            x, y = math.cos(a) * o, math.sin(a) * o - k * .055
            q = h * (1 - .2 * i)
            m.tube([(x, y, .02), (x * 1.3, y, q * .35), (x * .7 + .02, y, q * .72), (x + .035, y, q)], [r * .55, r * .75, r * .38, .006], 'glow', c, seg=12, ao=1)


@model()
def lantern(m):
    c = '#2e464c'
    m.lathe(soft([(0, 0), (.095, 0), (.095, .035), (.075, .05), (0, .05)], .01), 'gloss', c, 20)
    m.lathe([(.055, .05), (.068, .13), (.055, .22)], 'glow', '#ffdc88', 18, angle=180, ao=1)
    for i in range(4):
        a = TAU * (i + .5) / 4
        m.tube([(math.cos(a) * .078, math.sin(a) * .078, .045), (math.cos(a) * .078, math.sin(a) * .078, .225)], .006, 'gloss', c, seg=6)
    m.lathe(soft([(.0, .22), (.09, .22), (.09, .24), (.04, .285), (.03, .31), (0, .312)], .006), 'gloss', c, 20)
    m.tube([(-.07, 0, .235), (-.075, 0, .33), (0, 0, .4), (.075, 0, .33), (.07, 0, .235)], .006, 'gloss', c, seg=7)


@model()
def bedroll(m):
    m.box((0, 0, .07), (.42, .9, .06), 'cloth', '#f5e8ce', .055, 4, puff=.02)
    def S(u, v):
        x = (u - .5) * 2
        o = max(0, abs(x) - .8) / .2
        return (x * .455, -.92 + v * 1.25, .19 + .014 * math.sin(v * 8 + x * 2) * (1 - o) + .02 * math.sin(x * 6) * (1 - o) - o ** 1.5 * .135)
    m.skin(S, (0, 1), (0, 1), 'blanket', nu=30, nv=24, angle=180)
    m.box((0, .34, .2), (.45, .08, .02), 'cloth', '#f5e8ce', .018, 3)
    m.box((0, .66, .2), (.29, .17, .055), 'cloth', '#faf4e6', .05, 4, puff=.04)


@model()
def barrel(m):
    n = 14
    for i in range(n):
        a = TAU * i / n
        def S(u, v, a=a):
            q = a + (u - .5) * TAU / n * .96
            r = .265 + .055 * math.sin(math.pi * v)
            k = r - .008 * abs(u - .5) * 2
            return (math.cos(q) * k, math.sin(q) * k, v * .76)
        m.skin(S, (0, 1), (0, 1), 'wood', mix('#96633c', '#b88252', m.r.random()), nu=3, nv=10, angle=180)
    m.lathe([(.262, .7), (.0, .7)][::1], 'wood', '#b88252', 28)
    m.lathe([(.25, 0), (.265, .0), (.268, .02)], 'wood', '#7d5033', 28)
    m.lathe([(.27, .745), (.262, .765), (.245, .765), (.242, .7)], 'wood', '#96633c', 28)
    for z, r in ((.09, .29), (.24, .315), (.52, .315), (.67, .29)):
        m.lathe([(r - .012, z - .028), (r + .004, z - .026), (r + .004, z + .026), (r - .012, z + .028)], 'metal', '#6e788a', 32)


@model()
def signpost(m):
    """Cozy storybook mahogany board with a warm roof cap, golden sun emblem, and wildflower tuft at its feet."""
    for s in (-1, 1):
        m.box((s * .30, .0, .38), (.042, .042, .42), 'wood', DARK_WOOD, .012)
    m.box((0, -.01, .58), (.46, .045, .24), 'wood', '#7a3e2e', .018)
    m.box((0, -.01, .86), (.52, .12, .05), 'wood', '#9b5539', .02, rot=(10, 0, 0))
    # Painted golden sun emblem on the front face.
    m.drum((0, -.058, .58), .078, .008, 'paint', '#f7d982', .003, seg=20, rot=(90, 0, 0))
    for i in range(8):
        a = TAU * i / 8
        m.box((math.cos(a) * .115, -.059, .58 + math.sin(a) * .115), (.028, .005, .009), 'paint', '#f7d982', .002, 1, rot=(0, math.degrees(a), 0))
    # Little daisies and lush dark grass tucked around the posts.
    for i in range(11):
        a = i * 2.4
        rx, ry = math.cos(a) * .28, math.sin(a) * .12
        m.leaf((rx, ry, -.01), (math.cos(a) * .6, math.sin(a) * .6, 1), (math.cos(a), math.sin(a), .1), .17, .045, 'plant', '#4a802e', bend=.45, normals=(0, 0, 1))
        if i % 3 == 0:
            p = Vector((rx * 1.15, ry * 1.15 - .05, .14))
            for k in range(6):
                b = TAU * k / 6 + i
                m.leaf(p, (math.cos(b), math.sin(b), .3), (0, 0, 1), .05, .03, 'petal', '#fffaf0', bend=.15, n=2, normals=(0, 0, 1))
            m.ball((p.x, p.y, p.z + .01), .016, 'matte', '#eda426', 8)


def handle(m, z0, z1, grip):
    m.tube([(0, 0, z0), (0, .008, (z0 + z1) / 2), (0, 0, z1)], [.026, .021, .024], 'wood', '#c68f5c', seg=12)
    for i in range(5):
        m.ring((0, .002, z0 + .02 + i * .027), .026, .011, 'cloth', grip, seg=14)


@model(False)
def axe(m):
    handle(m, -.12, .53, '#a84434')
    with m.at((0, 0, .45), (0, 0, 90)):
        m.plate([(-.05, -.045), (.04, -.05), (.12, -.085), (.18, -.12), (.2, -.06), (.205, .0), (.2, .06), (.18, .12), (.12, .085), (.04, .05), (-.05, .045)], .05, 'chrome', '#aab4c6', .016)
        m.plate([(.155, -.11), (.19, -.128), (.215, -.06), (.222, .0), (.215, .06), (.19, .128), (.155, .11), (.17, 0)], .022, 'chrome', '#f4f7fb', .009)


@model(False)
def pickaxe(m):
    handle(m, -.12, .54, '#3f6490')
    m.box((0, 0, .5), (.038, .06, .045), 'chrome', '#8f9bb0', .014)
    for s in (-1, 1):
        m.tube([(0, s * .04, .505), (0, s * .15, .49), (0, s * .245, .44), (0, s * .305, .37)], [.036, .032, .022, .006], 'chrome', '#aab4c6', seg=4, angle=30)


@model(False)
def straw_hat(m):
    m.lathe(spline([(.28, .0), (.4, .012), (.5, -.03), (.505, -.02), (.4, .03), (.285, .03), (.272, .12), (.235, .21), (.13, .25), (.001, .255)], 40), 'straw', '#ffffff', 40, angle=180, wave=lambda a, t: 1 + .02 * math.sin(a * 5) * (t < .5))
    m.lathe([(.5, -.03), (.4, .008), (.27, .0), (.25, .15), (0, .2)], 'straw', '#cea968', 32, angle=180)
    m.lathe([(.286, .028), (.292, .035), (.284, .095), (.276, .1)], 'cloth', '#cf4436', 36, angle=90)
    m.box((.2, -.215, .065), (.05, .012, .035), 'cloth', '#cf4436', .01, rot=(0, 20, 43))
    m.box((.24, -.2, .04), (.04, .01, .03), 'cloth', '#b8382e', .01, rot=(0, -25, 43))


@model()
def journal(m):
    m.box((0, 0, .045), (.148, .19, .032), 'matte', '#fff6e0', .008)
    for z in (.01, .08):
        m.box((0, 0, z), (.158, .2, .008), 'cloth', '#355c88', .007)
    m.box((-.155, 0, .045), (.01, .2, .043), 'cloth', '#2b4d74', .009)
    m.box((.09, 0, .046), (.012, .203, .046), 'cloth', '#a84434', .006)
    m.box((-.01, .03, .0895), (.075, .05, .002), 'matte', '#fff0cf', .002, 1)
    m.leaf((-.03, .0, .093), (.6, 1, 0), (0, 0, 1), .09, .05, 'leaves', '#559042', n=4, bend=0, normals=(0, 0, 1))


@model()
def photo(m):
    with m.at((0, 0, 0), (-12, 0, 0)):
        m.box((0, 0, .17), (.18, .014, .16), 'wood', '#ce9a42', .01)
        m.box((0, -.014, .17), (.15, .005, .13), 'matte', '#fffaf0', .003, 1)
        m.box((0, -.019, .18), (.125, .004, .1), 'matte', '#9bcde0', .002, 1)
        m.box((0, -.022, .108), (.125, .003, .03), 'matte', '#6ea44e', .002, 1)
        for x, c, hair, q in ((-.045, '#4c7c80', '#e2dcd2', 1), (.05, '#cf644e', '#6f4e38', .84)):
            m.ball((x, -.026, .115), (.036 * q, .006, .045 * q), 'matte', c, 12, ao=1)
            m.ball((x, -.032, .18 * (.55 + .45 * q)), (.034 * q, .006, .034 * q), 'matte', '#f2cda8', 14, ao=1)
            m.ball((x, -.031, .2 * (.55 + .45 * q)), (.037 * q, .005, .02 * q), 'matte', hair, 12, ao=1)
    m.box((0, .05, .09), (.05, .006, .1), 'wood', '#a06e40', .004, rot=(22, 0, 0))


@model()
def coins(m):
    def coin(x, y, z, turn=(0, 0, 0)):
        m.lathe(soft([(0, 0), (.115, 0), (.115, .032), (.095, .032), (.092, .027), (0, .027)], .005), 'chrome', '#f0b228', 28, at=(x, y, z), rot=turn)
        m.plate([(math.cos(math.pi / 2 + i * math.pi / 5) * (.055 if i % 2 == 0 else .026), math.sin(math.pi / 2 + i * math.pi / 5) * (.055 if i % 2 == 0 else .026)) for i in range(10)], .008, 'chrome', '#ffd54e', .002, at=(x, y, z + .03), rot=(-90 + turn[0], 0, 0))
    for i in range(5):
        coin(-.06 + (i % 2) * .016, .012 * (i % 3), i * .035)
    for i in range(2):
        coin(.17 - i * .02, -.05, i * .035)
