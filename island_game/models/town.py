"""The street: houses, the road, what stands along it, and the limousine."""
from kit import *

IRON, CREAM = '#3f5d63', '#fff6e6'


class Hull:
    """A smooth body through cross-sections: (y, middle height, half width, half height up, half height down, boxiness)."""
    def __init__(self, sections, n=48):
        s = spline(sections, n)
        self.y, self.s = s[:, 0], s

    def __call__(self, u, y):
        """u goes round from the right side over the top, 0 to 1. y is along the body."""
        v = [np.interp(y, self.y, self.s[:, i]) for i in range(1, 6)]
        a = u * TAU
        c, s = math.cos(a), math.sin(a)
        e = 2 / max(v[4], 1.2)
        x = math.copysign(abs(c) ** e, c) * v[1]
        z = math.copysign(abs(s) ** e, s) * (v[2] if s > 0 else v[3])
        return (x, y, v[0] + z)


def panel(m, hull, u, y, mat, color, out=.008, nu=8, nv=8, thick=.02, **k):
    m.skin(lambda a, b: hull(a, b), u, y, mat, color, nu=nu, nv=nv, out=-out if y[1] > y[0] else out, thick=0, angle=180, **k)


def window(m, x, y, z, w, h, frame=CREAM, panes=(2, 2), box=None, shut=None, arch=False):
    """A window in a wall that faces -y, with a frame, a sill, and maybe shutters and a box of flowers."""
    m.box((x, y + .04, z), (w, .03, h), 'glass', '#ffffff', .004, 1)
    m.box((x, y + .06, z - h * .1), (w * .8, .01, h * .7), 'cloth', '#fff3df', .004, 1)
    for s in (-1, 1):
        m.box((x + s * w, y - .01, z), (.055, .07, h + .05), 'paint', frame, .015)
        m.box((x, y - .01, z + s * h), (w + .05, .07, .055), 'paint', frame, .015)
    for i in range(1, panes[0]):
        m.box((x - w + 2 * w * i / panes[0], y, z), (.02, .025, h), 'paint', frame, .008, 1)
    for i in range(1, panes[1]):
        m.box((x, y, z - h + 2 * h * i / panes[1]), (w, .025, .02), 'paint', frame, .008, 1)
    m.box((x, y - .1, z - h - .08), (w + .13, .14, .045), 'paint', frame, .018)
    m.box((x, y - .05, z + h + .11), (w + .1, .09, .06), 'paint', frame, .018)
    if shut is not None:
        for s in (-1, 1):
            q = x + s * (w + .06 + w * .5)
            m.box((q, y - .02, z), (w * .48, .03, h + .03), 'wood', shut, .012)
            for i in range(7):
                m.box((q, y - .055, z - h * .82 + i * h * .273), (w * .37, .012, h * .1), 'wood', mix(shut, '#ffffff', .12), .008, 1, rot=(-24, 0, 0))
    if box:
        flowers(m, x, y - .2, z - h - .02, w * 1.0, box)


def flowers(m, x, y, z, w, tones, deep=.1):
    m.box((x, y, z), (w, deep, .09), 'wood', '#a8734f', .02)
    n = int(w * 52)
    for i in range(n):
        p = (x + m.r.uniform(-w, w) * .95, y + m.r.uniform(-deep, deep) * .9, z + .08)
        a = m.r.uniform(0, TAU)
        d = (math.cos(a) * .7, math.sin(a) * .7, m.r.uniform(.4, 1.2))
        m.leaf(p, d, (0, 0, 1), m.r.uniform(.12, .2), .08, 'leaves', mix('#4a9a55', '#93d274', m.r.random()), bend=.4, n=3, normals=(d[0] * .4, d[1] * .4, 1), ao=.85)
        if i % 3 == 0:
            q = (p[0] + d[0] * .1, p[1] + d[1] * .1, p[2] + d[2] * .12)
            c = tones[i // 3 % len(tones)]
            for k in range(5):
                b = TAU * k / 5 + a
                m.leaf(q, (math.cos(b), math.sin(b) - .3, .6), (0, 0, 1), .052, .045, 'petal', c, n=2, normals=(0, -.4, .9), ao=1)
            m.ball(q, .014, 'matte', '#ffe9a0', 8, ao=1)


def house(name, wall, trim, tone, floors, roof, style):
    """A town house of 6.25 metres wide with a shop below. The front is at y = -3."""
    @model(name=name, reach=.7)
    def _(m):
        w, y, g, f = 3.12, -3, 3.3, 2.75
        m.seg = 1
        top = g + floors * f
        plain = style in ('plaster',)
        m.box((0, 0, (g + top) / 2), (w, 3, (top - g) / 2), 'plaster' if plain else 'bricks', wall, .01, 1, grain=2)
        # The shop: a base, pillars, a door and a window with things in it.
        m.box((0, .25, g / 2), (w, 2.75, g / 2), 'plaster', mix(wall, trim, .35), .01, 1)
        m.box((0, y + .12, .14), (w, .16, .14), 'plaster', '#b9aca0', .02)
        for x in (-w + .16, .42, w - .16):
            m.box((x, y + .1, g / 2), (.16, .14, g / 2), 'paint', tone, .025)
            m.box((x, y + .05, .3), (.19, .14, .16), 'paint', mix(tone, '#ffffff', .12), .025)
            m.box((x, y + .05, g - .56), (.19, .14, .07), 'paint', mix(tone, '#ffffff', .12), .025)
        # The sign above it.
        m.box((0, y + .04, g - .26), (w, .16, .24), 'paint', tone, .025)
        m.box((0, y - .16, g - .02), (w + .06, .32, .05), 'paint', trim, .02)
        m.box((0, y - .1, g - .1), (w + .02, .24, .04), 'paint', trim, .02)
        m.box((-1.2, y - .14, g - .27), (1.05, .03, .15), 'paint', CREAM, .02)
        for i in range(5 + len(name) % 2):
            h = [.075, .05, .075, .05, .06, .075][i % 6]
            m.box((-1.85 + i * .26, y - .18, g - .27), (.07 if i % 2 else .05, .012, h), 'paint', tone, .02)
        cx, cw = -1.28, 1.42
        m.box((cx, y + .32, 1.62), (cw, .015, .98), 'glass', '#ffffff', .004, 1)
        m.box((cx, y + .22, .58), (cw + .04, .14, .06), 'paint', trim, .02)
        m.box((cx, y + .22, .4), (cw, .06, .2), 'paint', mix(tone, '#ffffff', .1), .015)
        for i in range(4):
            m.box((cx - cw + 2 * cw * i / 3, y + .26, 1.65), (.03, .05, 1.02), 'paint', trim, .012)
        m.box((cx, y + .26, 2.28), (cw, .04, .03), 'paint', trim, .012)
        # The door, set back a little.
        dx = 1.7
        m.box((dx, y + .42, 1.35), (.66, .05, 1.32), 'wood', mix(tone, '#3a2f3a', .15), .02)
        m.box((dx, y + .36, 1.62), (.42, .02, .82), 'glass', '#ffffff', .01, 1)
        for s in (-1, 1):
            m.box((dx + s * .45, y + .35, 1.62), (.03, .03, .87), 'wood', trim, .01)
            m.box((dx, y + .35, 1.62 + s * .85), (.45, .03, .03), 'wood', trim, .01)
        m.box((dx, y + .35, .44), (.45, .025, .22), 'wood', mix(tone, '#ffffff', .1), .02)
        m.tube([(dx - .53, y + .36, 1.0), (dx - .53, y + .27, 1.02), (dx - .53, y + .27, 1.32), (dx - .53, y + .36, 1.34)], .018, 'metal', '#e9bb58', steps=14, up=(1, 0, 0))
        m.box((dx, y + .12, .08), (.8, .34, .08), 'plaster', '#cfc3b6', .03)
        m.box((dx, y + .33, 2.78), (.6, .02, .1), 'glass', '#ffffff', .01, 1)
        # A striped awning with a scalloped edge.
        n = 10
        for i in range(n):
            c = tone if i % 2 == 0 else CREAM
            x0 = cx - 1.62 + i * 3.24 / n
            x = x0 + 1.62 / n
            def S(u, v, x0=x0):
                return (x0 + u * 3.24 / n, y - .02 - v * 1.02, 2.72 - v * .42 - .05 * math.sin(math.pi * v))
            m.skin(S, (0, 1), (1, 0), 'cloth', c, nu=2, nv=8, angle=180)
            m.skin(S, (0, 1), (0, 1), 'cloth', mix(c, '#5a4a60', .3), nu=2, nv=8, angle=180, out=0)
            e = 1.62 / n
            m.plate([(-e, 0)] + [(-e * math.cos(math.pi * k / 6), -.1 - .07 * math.sin(math.pi * k / 6)) for k in range(7)] + [(e, 0)], .014, 'cloth', c, .003, at=(x, y - 1.04, 2.305))
        for s in (-1, 1):
            m.tube([(cx + s * 1.58, y + .02, 2.1), (cx + s * 1.58, y - .98, 2.3)], .018, 'metal', IRON)
        # The floors above.
        shut = {'plaster': '#5f8f8a', 'shutters': mix(tone, '#ffffff', .1)}.get(style)
        for k in range(floors):
            z = g + f * (k + .52)
            for i in range(3):
                x = (i - 1) * 2.02
                window(m, x, y, z, .46, .78, trim, (2, 3), box=(('#f58a9b', '#fff0b0', '#ff7a6b') if (i + k + floors) % 3 == 0 else None), shut=shut)
            if k:
                m.box((0, y - .03, g + f * k), (w + .02, .08, .06), 'paint', trim, .02)
        # The cornice and the roof.
        m.box((0, y - .14, top + .06), (w + .02, .3, .08), 'paint', trim, .03)
        m.box((0, y - .06, top - .12), (w, .16, .1), 'paint', trim, .03)
        for i in range(13):
            m.box((-w + .16 + i * (2 * w - .32) / 12, y - .22, top - .06), (.055, .14, .08), 'paint', trim, .02)
        if style == 'plaster':
            m.box((0, .1, top + .3), (w, 2.9, .24), 'plaster', trim, .03)
        else:
            def R(u, v):
                return (-w - .02 + u * (2 * w + .04), y - .3 + v * 2.6, top + .12 + v * 1.9)
            m.skin(R, (0, 1), (0, 1), 'roof', roof, nu=8, nv=5)
            m.box((0, .9, top + .9), (w - .02, 1.4, 1), 'plaster', roof, .02, 1)
            for x in (-1.5, 1.5):
                m.box((x, y + .75, top + .95), (.55, .65, .6), 'plaster', wall, .02)
                m.box((x, y + .06, top + .95), (.4, .03, .42), 'glass', '#ffffff', .01, 1)
                for s in (-1, 1):
                    m.box((x + s * .42, y + .05, top + .95), (.05, .06, .48), 'paint', trim, .015)
                    m.box((x, y + .05, top + .95 + s * .43), (.46, .06, .05), 'paint', trim, .015)
                m.box((x, y + .02, top + .95), (.02, .03, .42), 'paint', trim, .008, 1)
                m.plate([(-.68, 0), (.68, 0), (0, .5)], 1.5, 'roof', roof, .02, at=(x, y + .66, top + 1.53))
        m.box((w - .6, .8, top + 1.6), (.3, .24, .8), 'bricks', '#c98d76', .02)
        m.box((w - .6, .8, top + 2.42), (.36, .3, .06), 'plaster', trim, .02)
        for i in (-1, 1):
            m.lathe([(.09, 0), (.075, .28), (.055, .28), (.06, 0)], 'matte', '#c9704f', 14, at=(w - .6 + i * .14, .8, top + 2.46))


house('house_a', '#e08f74', '#fff3e0', '#3f8284', 2, '#6d5a66', 'brick')
house('house_b', '#f5dca6', '#fffaf0', '#c9604e', 2, '#b0614c', 'plaster')
house('house_c', '#9fc0c6', '#fff8ec', '#d9923c', 3, '#5d7285', 'brick')
house('house_d', '#e3a9ab', '#fff6ee', '#4f73a6', 2, '#7a5a5a', 'shutters')


@model(False)
def road(m):
    m.box((0, 0, -.1), (10, 2.6, .1), 'asphalt', '#ffffff', .001, 1, cell=2)
    for x in (-7.5, -2.5, 2.5, 7.5):
        m.box((x, 0, .002), (1.1, .06, .004), 'matte', '#fff4d2', .003, 1)


@model(False)
def sidewalk(m):
    m.box((0, .06, .02), (10, 1.44, .12), 'pavement', '#ffffff', .004, 1, cell=1)
    for i in range(16):
        m.box((-9.375 + i * 1.25, -1.51, .015), (.618, .13, .13), 'stone', '#ddd6cf', .035, 3)
    m.box((3.5, -1.72, .006), (.36, .1, .006), 'metal', '#6b6f7c', .004, 1)


@model()
def lamppost(m):
    m.lathe(spline([(.17, 0), (.17, .06), (.12, .1), (.13, .2), (.09, .32), (.06, .5), (.05, .55)], 30), 'gloss', IRON, 20, angle=60)
    m.lathe([(.052, .5), (.042, 2.5), (.06, 2.52), (.06, 2.57), (.04, 2.6), (.036, 2.75)], 'gloss', IRON, 14, angle=40)
    m.tube([(-.26, 0, 2.42), (.26, 0, 2.42)], .018, 'gloss', IRON)
    for s in (-1, 1):
        m.ball((s * .26, 0, 2.42), .032, 'gloss', IRON, 10)
        m.tube([(s * .04, 0, 2.2), (s * .16, 0, 2.27), (s * .19, 0, 2.4)], .012, 'gloss', IRON, seg=8)
    m.lathe([(.036, 2.74), (.1, 2.79), (.105, 2.82), (0, 2.82)], 'gloss', IRON, 6)
    m.lathe([(.085, 2.82), (.15, 3.12), (0, 3.12)], 'glow', '#ffedb8', 6, ao=1)
    for i in range(6):
        a = TAU * i / 6
        m.tube([(math.cos(a) * .092, math.sin(a) * .092, 2.81), (math.cos(a) * .158, math.sin(a) * .158, 3.13)], .01, 'gloss', IRON, seg=6)
    m.lathe([(.18, 3.12), (.185, 3.15), (.06, 3.28), (.05, 3.32), (0, 3.33)], 'gloss', IRON, 6)
    m.ball((0, 0, 3.36), .035, 'gloss', IRON, 10)


@model()
def bench(m):
    for i in range(4):
        m.box((0, -.2 + i * .115, .43 + (.012 if i in (0, 3) else 0)), (.8, .047, .018), 'wood', '#c08a5e', .014)
    for i in range(3):
        m.box((0, .26 + i * .028, .58 + i * .125), (.8, .015, .05), 'wood', '#c08a5e', .013, rot=(-12, 0, 0))
    for s in (-1, 1):
        x = s * .62
        m.tube([(x, -.22, .4), (x, .1, .4), (x, .24, .46), (x, .34, .9)], .022, 'gloss', IRON, seg=8)
        m.tube([(x, -.2, .4), (x, -.22, .2), (x, -.27, 0)], .024, 'gloss', IRON, seg=8)
        m.tube([(x, .16, .42), (x, .2, .2), (x, .28, 0)], .024, 'gloss', IRON, seg=8)
        m.tube([(x, .27, .62), (x, .05, .66), (x, -.2, .63), (x, -.25, .56), (x, -.2, .42)], .02, 'gloss', IRON, seg=8)


@model()
def hydrant(m):
    c, y = '#d9483b', '#efc04c'
    m.lathe(soft([(0, 0), (.16, 0), (.16, .05), (.1, .07), (.1, .4), (.13, .41), (.13, .45), (.11, .47), (.09, .54), (.04, .58), (0, .58)], .01), 'gloss', c, 24)
    m.lathe(soft([(0, .57), (.035, .57), (.035, .62), (0, .62)], .006), 'gloss', y, 6)
    for s in (-1, 1):
        m.drum((s * .09, 0, .31), .05, .07, 'gloss', c, .008, seg=16, rot=(0, 90 * s, 0))
        m.drum((s * .155, 0, .31), .042, .035, 'gloss', y, .01, .032, 6, rot=(0, 90 * s, 0))
    m.drum((0, -.08, .29), .062, .07, 'gloss', c, .008, seg=18, rot=(90, 0, 0))
    m.drum((0, -.148, .29), .054, .035, 'gloss', y, .012, .04, 6, rot=(90, 0, 0))
    for i in range(6):
        a = TAU * i / 6
        m.ball((math.cos(a) * .135, math.sin(a) * .135, .055), .014, 'gloss', y, 8)


@model()
def planter(m):
    for z in (.1, .25, .4):
        m.box((0, 0, z), (.62, .3, .07), 'wood', '#bd875b', .015)
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.box((sx * .6, sy * .28, .25), (.045, .045, .25), 'wood', '#9c6a45', .015)
    m.box((0, 0, .46), (.58, .26, .02), 'matte', '#6b4a3a', .01)
    flowers(m, 0, 0, .39, .56, ['#ff8fa3', '#fff0b0', '#ff7a6b', '#ffffff'], .25)
    flowers(m, 0, 0, .39, .5, ['#ff8fa3', '#fff0b0'], .2)


# The limousine drives to +y.
BODY = Hull([(-3.02, .6, .66, .2, .2, 3), (-2.9, .62, .8, .3, .32, 4.4), (-2.3, .62, .87, .33, .34, 5), (-1.2, .62, .9, .33, .34, 5), (0, .62, .9, .33, .34, 5), (1.2, .62, .9, .33, .34, 5),
             (1.9, .62, .89, .31, .34, 5), (2.6, .6, .85, .27, .32, 4.6), (2.95, .56, .78, .2, .26, 4), (3.06, .54, .66, .14, .18, 3)], 60)
CABIN = Hull([(-2.32, .88, .7, .02, .2, 4), (-1.98, .9, .72, .34, .2, 4), (-1.72, .9, .73, .5, .2, 4), (-1, .9, .745, .535, .2, 4), (0, .9, .75, .54, .2, 4), (.8, .9, .74, .52, .2, 4), (1.02, .9, .73, .44, .2, 4), (1.62, .88, .7, .02, .2, 4)], 60)


@model()
def limo(m):
    col, dark = '#20243a', '#14151f'
    lower = lambda u, y: BODY(u, y)
    m.skin(lower, (0, 1), (3.06, -3.02), 'gloss', col, nu=48, nv=48, angle=180)
    for y in (3.06, -3.02):
        r = [BODY(i / 40, y) for i in range(40)]
        m.add(r + [(0, y, .55)], [((i + 1) % 40, i, 40) if y > 0 else (i, (i + 1) % 40, 40) for i in range(40)], 'gloss', col, angle=180)
    m.skin(lambda u, y: CABIN(u, y), (0, 1), (1.62, -2.32), 'gloss', col, nu=48, nv=44, angle=180)

    def tapered(y, z):
        """A point on the side of the cabin at some height."""
        lo, hi = 0, .25
        for _ in range(24):
            mid = (lo + hi) / 2
            if CABIN(mid, y)[2] < z:
                lo = mid
            else:
                hi = mid
        return CABIN(lo, y)
    for s in (-1, 1):
        for a, b in ((.18, .95), (-.72, .08), (-1.62, -.82)):
            for lip, mat, c in ((.03, 'chrome', '#eef1f6'), (0, 'glass', '#8fb4c4')):
                def W(u, v, a=a, b=b, lip=lip):
                    y = a - lip + (b - a + 2 * lip) * u
                    z = 1.0 - lip + (.29 + 2 * lip) * v
                    lean = .16 * v if b > .9 else 0
                    p = tapered(y - lean * u, z)
                    return (s * (p[0] + (.006 if lip else .012)), p[1], p[2])
                m.skin(W, (0, 1) if s > 0 else (1, 0), (0, 1), mat, c, nu=10, nv=6, angle=180)
    # Front and rear window lie on the slopes of the cabin.
    for a, b in ((1.10, 1.56), (-2.26, -1.93)):
        for lip, mat, c in ((.03, 'chrome', '#eef1f6'), (0, 'glass', '#9fc2d0')):
            def W(u, v, a=a, b=b, lip=lip):
                y = a - lip + (b - a + 2 * lip) * v
                h = CABIN(.25, y)
                w = (CABIN(.04, y)[0]) * .9 + lip
                x = (u - .5) * 2 * w
                k = CABIN(.25 - .16 * (u - .5) * 2, y)
                n = Vector((0, .55 if a > 0 else -.55, .8)).normalized() * (.012 if lip else .02)
                return (x, y + n.y, h[2] - (x / w) ** 4 * .02 + n.z)
            m.skin(W, (0, 1), (0, 1), mat, c, nu=14, nv=8, angle=180)
    # Wheel arches, sills, bumpers and lights.
    for y in (-1.95, 1.95):
        for s in (-1, 1):
            m.lathe([(0, 0), (.43, 0), (.43, .016), (0, .017)], 'matte', dark, 32, at=(s * .885, y, .37), rot=(0, 90 * s, 0), ao=.35)
            arc = [(s * .905, y + math.cos(a) * .44, .37 + math.sin(a) * .44) for a in [math.pi * (-.06 + 1.12 * i / 16) for i in range(17)]]
            m.tube(arc, .024, 'gloss', col, seg=8, steps=32)
    for s in (-1, 1):
        m.tube([(s * .905, -1.46, .5), (s * .912, 0, .5), (s * .905, 1.46, .5)], .014, 'chrome', '#f4f6fa', seg=8)
        m.tube([(s * .895, -1.46, .32), (s * .9, 0, .31), (s * .895, 1.46, .32)], .035, 'gloss', dark, seg=8)
        for y in (.86, -.02, -.95):
            m.tube([(s * .905, y, .78), (s * .935, y - .03, .785), (s * .935, y - .13, .785), (s * .905, y - .16, .78)], .012, 'chrome', '#f4f6fa', seg=8)
        for y in (.99, .12, -.77, -1.66):
            m.tube([(s * .902, y, .36), (s * .909, y, .62), (s * .895, y, .86)], .004, 'matte', dark, seg=5, ao=1)
        m.tube([(s * .74, 1.02, 1.0), (s * .88, 1.08, 1.03)], .016, 'chrome', '#f4f6fa', seg=8)
        m.ball((s * .95, 1.09, 1.05), (.085, .04, .06), 'gloss', col, 16)
        # Lamps in chrome rings.
        with m.at((s * .56, 2.985, .6), (-90, 0, 0)):
            m.ring((0, 0, .03), .115, .02, 'chrome', '#f4f6fa')
            m.lathe([(.112, .0), (.105, .04), (.06, .07), (0, .08)], 'glow', '#fff6d6', 22, angle=180, ao=1)
        m.box((s * .6, -2.985, .64), (.14, .03, .06), 'glow', '#f0503f', .025, 3, ao=1)
    for y, z in ((3.09, .4), (-3.05, .4)):
        f = 1 if y > 0 else -1
        m.tube([(-.88, y - f * .3, z), (-.78, y - f * .05, z), (0, y + f * .02, z), (.78, y - f * .05, z), (.88, y - f * .3, z)], .055, 'chrome', '#f4f6fa', seg=10, flat=1.2)
    m.box((0, 3.05, .57), (.34, .03, .13), 'chrome', '#f4f6fa', .03, 3)
    for i in range(9):
        m.box((-.28 + i * .07, 3.075, .57), (.012, .02, .105), 'chrome', '#cfd6e2', .006, 1)
    m.box((0, 3.07, .57), (.3, .012, .1), 'matte', dark, .01, 1, ao=.5)
    m.ball((0, 2.86, .8), (.018, .05, .035), 'chrome', '#f4f6fa', 10)
    m.box((0, 3.15, .4), (.2, .008, .05), 'paint', '#fffaf0', .006, 1)
    m.box((0, -3.12, .4), (.2, .008, .05), 'paint', '#ffd76a', .006, 1)


@model(False)
def wheel(m):
    for s in (-1, 1):
        with m.at((0, 0, 0), (0, 90 * s, 0)):
            m.lathe(soft([(0, 0), (.35, 0), (.36, .03), (.36, .1), (.32, .125), (.255, .125), (.235, .1), (0, .1)], .02), 'matte', '#2b2b35', 34)
            m.lathe(soft([(.262, .118), (.262, .13), (.225, .13), (.225, .118)], .003), 'paint', '#fbf6ea', 34)
            m.lathe(spline([(.215, .095), (.205, .12), (.15, .112), (.1, .135), (.05, .15), (0, .152)], 24), 'chrome', '#eef1f6', 30, angle=180)
            for i in range(10):
                a = TAU * i / 10
                m.ball((math.cos(a) * .165, math.sin(a) * .165, .116), (.018, .018, .008), 'chrome', '#c3cad6', 8)
