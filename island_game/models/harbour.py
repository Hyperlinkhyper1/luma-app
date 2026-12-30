"""The airport by the water and the seaplane."""
from kit import *
from town import Hull, IRON, flowers

WHITE, CORAL, TEAL = '#fbf5e9', '#e0705a', '#3f8284'


def glazing(m, x0, x1, y, z0, z1, n, frame='#ffffff', bars=1):
    m.box(((x0 + x1) / 2, y + .05, (z0 + z1) / 2), ((x1 - x0) / 2, .02, (z1 - z0) / 2), 'glass', '#ffffff', .004, 1)
    for i in range(n + 1):
        m.box((x0 + (x1 - x0) * i / n, y, (z0 + z1) / 2), (.05, .08, (z1 - z0) / 2 + .05), 'paint', frame, .015)
    for i in range(bars + 2):
        m.box(((x0 + x1) / 2, y, z0 + (z1 - z0) * i / (bars + 1)), ((x1 - x0) / 2, .07, .045), 'paint', frame, .015)


@model(reach=.9)
def terminal(m):
    # The hall, 18 metres wide, with a rounded roof on columns.
    m.box((0, .2, 1.95), (9, 2.8, 1.95), 'plaster', WHITE, .06)
    m.box((0, -2.62, .22), (9.05, .1, .22), 'stone', '#c9beb2', .03)
    glazing(m, -8.3, -.35, -2.72, .62, 3.0, 6)
    glazing(m, 2.5, 8.3, -2.72, .62, 3.0, 4)
    m.box((0, -.15, 3.98), (9.5, 3.6, .1), 'paint', CORAL, .05)
    m.box((0, -.15, 3.82), (9.35, 3.45, .08), 'paint', '#ffffff', .04)
    m.box((0, .4, 4.1), (9.1, 2.9, .06), 'plaster', '#e8ddcf', .03)
    for x in (-9.1, -4.4, -.2, 2.35, 9.1):
        m.lathe([(.17, 0), (.17, .16), (.12, .2), (.11, 3.6), (.17, 3.72), (.17, 3.78)], 'paint', '#ffffff', 16, at=(x, -3.35, 0), angle=40)
    # The entrance.
    m.box((1.06, -2.7, 1.42), (1.24, .12, 1.4), 'paint', TEAL, .04)
    for s in (-1, 1):
        m.box((1.06 + s * .55, -2.84, 1.3), (.5, .02, 1.24), 'glass', '#ffffff', .006, 1)
        for q in (-.5, .5):
            m.box((1.06 + s * .55 + q, -2.85, 1.3), (.035, .04, 1.27), 'chrome', '#eef1f5', .012)
        m.box((1.06 + s * .55, -2.85, .1), (.5, .035, .08), 'chrome', '#eef1f5', .012)
        m.tube([(1.06 + s * .12, -2.88, 1.0), (1.06 + s * .12, -2.94, 1.03), (1.06 + s * .12, -2.94, 1.47), (1.06 + s * .12, -2.88, 1.5)], .018, 'chrome', '#ffffff', steps=14, up=(1, 0, 0))
    m.box((1.06, -3.5, 3.05), (1.75, .85, .07), 'paint', TEAL, .04)
    m.box((1.06, -4.33, 3.05), (1.7, .03, .12), 'paint', '#ffffff', .02)
    # The upper floor with its own windows, and the sign.
    m.box((-5.2, .7, 4.95), (3, 2, .95), 'plaster', WHITE, .06)
    glazing(m, -7.9, -2.5, -1.36, 4.5, 5.6, 5, bars=0)
    m.box((-5.2, .45, 5.98), (3.3, 2.5, .09), 'paint', CORAL, .05)
    m.box((-5.2, .45, 5.84), (3.18, 2.38, .06), 'paint', '#ffffff', .03)
    for s in (-1, 1):
        m.box((4.8 + s * 1.2, -2.2, 4.35), (.05, .05, .35), 'metal', '#8893a8', .015)
    m.box((4.8, -2.35, 4.85), (1.85, .09, .5), 'paint', TEAL, .08, 4)
    m.box((4.8, -2.45, 4.85), (1.74, .01, .4), 'paint', mix(TEAL, '#ffffff', .1), .008, 1)
    plane = [(.9, 0), (.82, .08), (.35, .09), (-.05, .5), (-.22, .5), (0, .09), (-.5, .08), (-.68, .27), (-.82, .27), (-.72, 0), (-.82, -.27), (-.68, -.27), (-.5, -.08), (0, -.09), (-.22, -.5), (-.05, -.5), (.35, -.09), (.82, -.08)]
    m.plate([(x * .72, z * .72) for x, z in plane][::-1], .05, 'paint', '#ffffff', .01, at=(4.8, -2.48, 4.85))
    for x, n in ((-8.0, .8), (7.0, .8)):
        flowers(m, x, -3.0, .5, n, ['#ff8fa3', '#ffffff', '#fff0b0'], .16)
    m.box((3.2, .8, 4.4), (.6, .5, .3), 'metal', '#c9d1da', .04)
    for i in range(5):
        m.box((3.2, .29, 4.24 + i * .08), (.5, .01, .02), 'metal', '#8893a8', .005, 1)


@model()
def tower(m):
    m.lathe(soft([(0, 0), (1.25, 0), (1.25, .35), (1.02, .42), (.8, 5.6), (1.25, 6.25), (0, 6.25)], .12), 'plaster', WHITE, 32, angle=60)
    for z, r in ((1.9, .985), (3.9, .905)):
        m.lathe(soft([(r - .06, z - .2), (r + .015, z - .2), (r + .005, z + .2), (r - .06, z + .2)], .01), 'paint', CORAL, 32)
    m.box((0, -1.02, 1.05), (.42, .08, .95), 'wood', TEAL, .03)
    m.box((0, -1.0, 2.06), (.52, .16, .05), 'paint', '#ffffff', .02)
    for z in (2.9, 4.9):
        m.box((0, -.92 + (z - 2.9) * .035, z), (.2, .06, .3), 'glass', '#ffffff', .02)
    m.lathe(soft([(1.2, 6.2), (1.62, 6.3), (1.62, 6.42), (0, 6.42)], .03), 'paint', '#ffffff', 32)
    for i in range(16):
        a = TAU * i / 16
        m.tube([(math.cos(a) * 1.55, math.sin(a) * 1.55, 6.4), (math.cos(a) * 1.55, math.sin(a) * 1.55, 6.85)], .02, 'metal', '#ffffff', seg=6)
    m.ring((0, 0, 6.86), 1.55, .028, 'metal', '#ffffff', seg=40)
    m.lathe([(1.12, 6.42), (1.32, 7.75), (0, 7.75)], 'glass', '#ffffff', 10, angle=20)
    for i in range(10):
        a = TAU * i / 10
        m.tube([(math.cos(a) * 1.13, math.sin(a) * 1.13, 6.4), (math.cos(a) * 1.335, math.sin(a) * 1.335, 7.78)], .045, 'paint', '#ffffff', seg=8)
    m.lathe(soft([(1.3, 7.72), (1.62, 7.75), (1.62, 7.9), (1.2, 8.15), (.4, 8.4), (0, 8.42)], .05), 'paint', CORAL, 32, angle=60)
    m.tube([(.0, 0, 8.4), (0, 0, 9.6)], [.045, .02], 'metal', '#8893a8')
    m.tube([(-.3, 0, 9.0), (.3, 0, 9.0)], .015, 'metal', '#8893a8')
    m.ball((0, 0, 9.65), .08, 'glow', '#ff7a68', 14, ao=1)
    m.lathe(spline([(.02, 8.6), (.2, 8.7), (.3, 8.9)], 8), 'paint', '#ffffff', 18, at=(.7, 0, -.15), angle=180)


@model(False)
def apron(m):
    m.box((0, 4, -.5), (14, 10, .5), 'pavement', '#e6e2dd', .004, 1, cell=1.5)
    for i in range(20):
        m.box((-13.3 + i * 1.4, -6.05, -.03), (.692, .24, .1), 'stone', '#d6d0cb', .03)
    for j in range(3):
        for i in range(12):
            m.box((-12.83 + i * 2.333 + (j % 2) * 1.0 - .5, -6.03, -.38 - j * .46), (1.15, .13, .222), 'stone', mix('#a9a2a3', '#c4bcb8', m.r.random()), .05)
    m.box((0, -5.35, .003), (14, .05, .004), 'matte', '#ffd56b', .002, 1)
    for x in (-10, 10):
        for z in (-1.2, -.9, -.6, -.3):
            m.tube([(x - .22, -6.3, z), (x + .22, -6.3, z)], .022, 'metal', '#8893a8', seg=8)
        for s in (-1, 1):
            m.tube([(x + s * .22, -6.3, -1.5), (x + s * .22, -6.3, .1), (x + s * .22, -6.0, .16)], .024, 'metal', '#8893a8', seg=8)
        m.ring((x + 2.5, -6.25, -.5), .26, .11, 'matte', '#33333d', rot=(90, 0, 0))


@model()
def windsock(m):
    m.lathe(soft([(0, 0), (.2, 0), (.2, .1), (.07, .14), (.045, 3.0), (0, 3.02)], .02), 'paint', '#ffffff', 14)
    m.ring((.12, 0, 2.86), .19, .012, 'metal', '#8893a8', rot=(0, 90, 0))
    for i in range(5):
        def S(u, v, i=i):
            t = (i + v) / 5
            r = .19 * (1 - t * .5)
            a = u * TAU
            return (.12 + t * 1.45, math.cos(a) * r + math.sin(t * 5) * .06, 2.86 - t * t * .32 + math.sin(a) * r)
        m.skin(S, (0, 1), (0, 1), 'cloth', '#f0703f' if i % 2 == 0 else '#fffaf0', nu=18, nv=4, angle=180)
        m.skin(S, (0, 1), (1, 0), 'cloth', '#c9552f' if i % 2 == 0 else '#e8dfd0', nu=18, nv=4, angle=180)


@model()
def crate(m):
    c = '#d6a56f'
    for s in (-1, 1):
        for i in range(4):
            q = -.255 + i * .17
            m.box((q, s * .32, .36), (.08, .02, .32), 'wood', c, .008)
            m.box((s * .32, q, .36), (.02, .08, .32), 'wood', c, .008)
        for z in (.05, .67):
            m.box((0, s * .345, z), (.37, .022, .05), 'wood', '#b4804f', .012)
            m.box((s * .345, 0, z), (.022, .325, .05), 'wood', '#b4804f', .012)
        for e in (-1, 1):
            m.box((e * .325, s * .345, .36), (.045, .022, .27), 'wood', '#b4804f', .012)
            m.box((s * .345, e * .282, .36), (.022, .045, .27), 'wood', '#b4804f', .012)
        m.box((0, s * .344, .36), (.04, .015, .36), 'wood', '#b4804f', .01, rot=(0, 45, 0))
    for i in range(4):
        m.box((-.255 + i * .17, 0, .69), (.08, .32, .018), 'wood', mix(c, '#ffffff', .1), .008)


@model()
def suitcase(m):
    c, d = '#b86a45', '#7d4632'
    for s in (-1, 1):
        m.box((0, s * .052, .25), (.33, .05, .22), 'cloth', c, .045, 4)
    m.box((0, 0, .25), (.325, .012, .215), 'metal', '#e9bb58', .01)
    for x in (-.19, .19):
        m.box((x, 0, .25), (.025, .108, .226), 'cloth', d, .02)
        m.box((x, -.11, .33), (.034, .008, .03), 'metal', '#e9bb58', .008)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.ball((sx * .3, 0, .25 + sz * .19), (.045, .1, .045), 'cloth', d, 12)
    m.tube([(-.08, 0, .465), (-.075, 0, .525), (.075, 0, .525), (.08, 0, .465)], .016, 'cloth', d, steps=14, up=(0, 1, 0))
    m.box((.02, -.104, .2), (.05, .002, .035), 'paint', '#8fd0d6', .002, 1, rot=(0, 9, 0))


@model()
def bollard(m):
    m.lathe(soft([(0, 0), (.17, 0), (.17, .05), (.1, .08), (.085, .24), (.15, .31), (.155, .37), (.11, .42), (0, .43)], .025), 'gloss', IRON, 22, angle=60)
    for i in range(3):
        m.ring((0, 0, .11 + i * .035), .11, .018, 'straw', '#fbe9c4', seg=22)


@model()
def boat(m):
    """A little sailing boat, far out."""
    h = Hull([(-1.5, .3, .42, .16, .3, 2.6), (-.6, .3, .58, .16, .36, 2.6), (.5, .32, .5, .18, .36, 2.4), (1.4, .4, .12, .2, .26, 2), (1.62, .46, .02, .16, .1, 2)], 30)
    m.skin(h, (0, 1), (1.62, -1.5), 'gloss', '#ffffff', nu=28, nv=24, angle=180)
    m.box((0, -.1, .44), (.42, 1.1, .03), 'wood', '#d6a56f', .02)
    m.tube([(0, .3, .4), (0, .3, 3.3)], .035, 'wood', '#c08a5e')
    m.tube([(0, .3, .85), (0, -1.3, .8)], .03, 'wood', '#c08a5e')
    for a, b, c, col in (((0, .24, .95), (0, -1.25, .9), (0, .24, 3.2), '#fff8ea'), ((0, .42, .9), (0, 1.5, .62), (0, .36, 2.9), '#f08a6b')):
        def S(u, v, a=a, b=b, c=c):
            p = Vector(a).lerp(Vector(b), u).lerp(Vector(c), v)
            return (p.x + .25 * math.sin(math.pi * u) * (1 - v), p.y, p.z)
        m.skin(S, (0, 1), (0, .995), 'cloth', col, nu=8, nv=10, angle=180)
        m.skin(S, (1, 0), (0, .995), 'cloth', col, nu=8, nv=10, angle=180)


# The seaplane flies to +y.
FUSE = Hull([(-3.95, 2.3, .03, .1, .08, 2.1), (-3.5, 2.27, .13, .2, .17, 2.2), (-2.4, 2.16, .33, .4, .4, 2.4), (-1.3, 2.03, .54, .6, .56, 2.8), (-.5, 1.96, .67, .79, .63, 3.2), (.2, 1.94, .7, .87, .64, 3.4), (.85, 1.93, .7, .87, .64, 3.3),
              (1.15, 1.92, .69, .72, .63, 3), (1.5, 1.91, .67, .54, .61, 2.6), (1.9, 1.9, .64, .56, .58, 2.2), (2.35, 1.9, .61, .57, .56, 2.05), (2.56, 1.9, .54, .52, .5, 2)], 80)
RED, CR, YEL = '#d94a3d', '#fff8ea', '#f3b93f'


def wing(m, y, z, half, chord, thick, mat, color, tip=None, lift=.03, up=False):
    def S(u, v):
        a = u * TAU
        e = (1 - abs(v) ** 7) ** .5
        c = chord * (.82 + .18 * e) * max(e, .15)
        yy = math.cos(a)
        zz = math.sin(a) * thick * (.55 + .45 * yy) * 1.25 * max(e, .03)
        return (v * half, y + yy * c, z + zz + abs(v) * half * lift)
    if tip is None:
        m.skin(S, (0, 1), (-1, 1), mat, color, nu=28, nv=40, angle=180)
        return S
    m.skin(S, (0, 1), (-.8, .8), mat, color, nu=28, nv=24, angle=180)
    m.skin(S, (0, 1), (-1, -.8), mat, tip, nu=28, nv=16, angle=180)
    m.skin(S, (0, 1), (.8, 1), mat, tip, nu=28, nv=16, angle=180)
    return S


@model(reach=.8)
def seaplane(m):
    m.skin(FUSE, (0, 1), (1.55, -3.95), 'gloss', CR, nu=56, nv=64, angle=180)
    m.skin(FUSE, (0, 1), (2.56, 1.55), 'gloss', RED, nu=56, nv=18, angle=180)
    m.ring((0, 1.56, 1.905), 1, .02, 'gloss', '#ffffff', rot=(90, 0, 0), scale=(.665, .575, 1), seg=48)
    # The engine behind the propeller: a ring of cylinders in the mouth of the cowling.
    m.lathe([(.53, 0), (.47, .03), (.44, -.02), (.42, -.2)], 'gloss', RED, 40, at=(0, 2.55, 1.9), rot=(-90, 0, 0), scale=(1, .94, 1), angle=180)
    m.lathe([(.44, .0), (0, .001)], 'matte', '#33343f', 30, at=(0, 2.38, 1.9), rot=(-90, 0, 0), ao=.5)
    for i in range(9):
        a = TAU * i / 9
        for k in range(3):
            r = .2 + k * .075
            m.ball((math.cos(a) * r, 2.43, 1.9 + math.sin(a) * r), (.055, .05, .055), 'metal', '#8c92a3', 10)
    m.ball((0, 2.45, 1.9), (.16, .12, .16), 'metal', '#c9cfda', 18)
    # The windows are laid into the skin, each in a frame.
    def pane(u, y, color='#8fbccb'):
        du, dy = .012, .035
        m.skin(FUSE, (u[0] - du, u[1] + du), (y[1] + dy, y[0] - dy), 'gloss', '#ffffff', nu=12, nv=10, out=.008, angle=180)
        m.skin(FUSE, u, (y[1], y[0]), 'glass', color, nu=12, nv=10, out=.016, angle=180)
    for a, b in ((.062, .152), (.348, .438)):
        pane((a, b), (.32, .9))
        pane((a, b), (-.36, .2))
        pane((a + .01 if a < .2 else a - .005, b - .02 if a < .2 else b - .01), (-.98, -.5))
    pane((.13, .245), (1.0, 1.4))
    pane((.255, .37), (1.0, 1.4))
    # A red line along the side, with a thin yellow one below.
    for s in ((-.028, .018), (.482, .528)):
        m.skin(FUSE, s, (1.55, -3.3), 'gloss', RED, nu=4, nv=50, out=.007, angle=180)
    for s in ((-.05, -.038), (.538, .55)):
        m.skin(FUSE, s, (1.55, -3.0), 'gloss', YEL, nu=3, nv=50, out=.007, angle=180)
    for x in (-1, 1):
        m.tube([(x * .69, .27, 1.42), (x * .712, .27, 1.9), (x * .69, .27, 2.3)], .008, 'matte', '#8a8f9c', seg=5)
        m.tube([(x * .715, .36, 1.84), (x * .735, .4, 1.84), (x * .735, .5, 1.84), (x * .715, .54, 1.84)], .012, 'chrome', '#f4f6fa', seg=6)
        m.tube([(x * .5, 2.2, 1.42), (x * .56, 1.7, 1.3), (x * .6, 1.2, 1.24)], .045, 'metal', '#7c8294', seg=10)
    # Wings, tail and struts.
    top = wing(m, .35, 2.9, 4.9, .74, .1, 'gloss', RED, CR)
    for s in (-1, 1):
        m.tube([(s * .62, .55, 1.5), (s * 2.6, .5, 2.9)], .042, 'gloss', CR, seg=10, flat=.5)
        m.tube([(s * 1.55, .52, 2.16), (s * 1.6, .1, 2.92)], .022, 'gloss', CR, seg=8)
        m.ball((s * 4.86, .4, 3.05), (.05, .09, .045), 'glow', '#7ee0a0' if s > 0 else '#ff7a68', 10, ao=1)
    m.box((0, .45, 2.84), (.5, .5, .07), 'gloss', CR, .06, 3)
    wing(m, -3.45, 2.36, 1.42, .4, .05, 'gloss', RED, CR, 0)
    fin = [(-.06, 0), (.86, 0), (.5, .34), (.2, 1.0), (.02, 1.13), (-.22, 1.1), (-.33, .95), (-.3, .3)]
    m.plate(spline(fin + [fin[0]], 40)[:-1][:, :2], .09, 'gloss', RED, .035, at=(0, -3.52, 2.38), rot=(0, 0, 90), angle=70)
    m.box((0, -3.62, 2.78), (.052, .012, .5), 'matte', '#a33a30', .004, 1)
    m.drum((-.046, -3.38, 2.95), .15, .004, 'paint', CR, .002, seg=24, rot=(0, -90, 0))
    m.drum((.046, -3.38, 2.95), .15, .004, 'paint', CR, .002, seg=24, rot=(0, 90, 0))
    # The floats.
    for s in (-1, 1):
        h = Hull([(-2.0, .52, .05, .05, .06, 2.4), (-1.7, .46, .2, .14, .16, 2.8), (-.5, .4, .3, .2, .26, 2.8), (.8, .4, .31, .2, .28, 2.8), (1.8, .46, .27, .18, .26, 2.6), (2.35, .56, .13, .11, .14, 2.3), (2.5, .6, .03, .04, .04, 2)], 50)
        with m.at((s * 1.12, 0, 0)):
            m.skin(h, (0, .5), (2.5, -2.0), 'gloss', YEL, nu=20, nv=40, angle=180)
            m.skin(h, (.5, 1), (2.5, -2.0), 'gloss', CR, nu=20, nv=40, angle=180)
            m.box((0, .3, .605), (.13, .9, .008), 'matte', '#5a5f70', .004, 1)
            m.plate([(-.1, 0), (.12, 0), (.03, .28), (-.08, .28)], .02, 'gloss', RED, .006, at=(0, -1.95, .45), rot=(0, 0, 90))
        for a, b in (((1.12, 1.35, .6), (.56, 1.1, 1.42)), ((1.12, -.75, .6), (.55, -.5, 1.42)), ((1.12, -.75, .6), (.56, 1.0, 1.42))):
            m.tube([(s * a[0], a[1], a[2]), (s * b[0], b[1], b[2])], .038, 'gloss', CR, seg=10, flat=.55)
    for y in (1.35, -.75):
        m.tube([(-1.12, y, .56), (1.12, y, .56)], .032, 'gloss', CR, seg=10)
    m.box((.0, 0, 1.31), (.0101, .01, .01), 'matte', '#000000', .001, 1)


@model(False)
def propeller(m):
    for s in (0, 180):
        with m.at((0, 0, 0), (0, s, 0)):
            def S(u, v):
                a = u * TAU
                w = .1 * math.sin(math.pi * min(1, v * .8 + .18)) ** .6 * (1 if v < .97 else .6)
                t = math.radians(38 - v * 22)
                x, y = math.cos(a) * w, math.sin(a) * w * .2
                return (x * math.cos(t) - y * math.sin(t), x * math.sin(t) + y * math.cos(t), .06 + v * .98)
            m.skin(S, (0, 1), (0, .84), 'gloss', '#4b4f60', nu=16, nv=16, angle=180)
            m.skin(S, (0, 1), (.84, 1), 'gloss', YEL, nu=16, nv=6, angle=180)
    m.lathe(spline([(.13, -.1), (.135, .02), (.1, .15), (.001, .24)], 16), 'gloss', YEL, 24, rot=(-90, 0, 0), angle=90)
