"""Trees, stones, flowers and what is picked up on the island."""
from kit import *


def crown(m, balls, low, high, leaf=.2, per=135, seed=1):
    """Leaves in bunches around a dark heart. Each bunch is a ball (x, y, z, radius)."""
    r = random.Random(seed)
    top, bottom = max(b[2] + b[3] for b in balls), min(b[2] - b[3] for b in balls)
    for x, y, z, q in balls:
        m.ball((x, y, z), (q * .9, q * .9, q * .8), 'leafcore', mix(low, '#1d4a3a', .08), seg=14, ao=.7)
        n = int(per * (q / .55) ** 2)
        for i in range(n):
            h = 1 - (i + .5) / n * 1.8
            a = i * 2.39996 + seed + r.uniform(-.2, .2)
            s = math.sqrt(max(0, 1 - h * h))
            d = Vector((math.cos(a) * s, math.sin(a) * s, h))
            p = Vector((x, y, z)) + Vector((d.x * q, d.y * q, d.z * q * .88)) * r.uniform(.86, .98)
            if any((p - Vector(b[:3])).length < b[3] * .7 for b in balls if b[:3] != (x, y, z)):
                continue
            side = d.cross(Vector((0, 0, 1)))
            side = side.normalized() if side.length > .05 else Vector((1, 0, 0))
            down = side.cross(d) * -1
            if down.z > 0:
                down = -down
            along = (down * .8 + d * .5 + side * r.uniform(-.6, .6)).normalized()
            t = (p.z - bottom) / (top - bottom)
            light = min(1, max(0, t * .85 + d.z * .22 + r.uniform(-.16, .16)))
            m.leaf(p, along, d, leaf * r.uniform(.85, 1.2), leaf * r.uniform(.72, .92), 'leaves', mix(low, high, light), bend=.3, cup=.12, n=3,
                   normals=tuple((d * .85 + Vector((0, 0, .35))).normalized()), ao=min(1, .5 + .3 * t + .25 * max(0, d.z + .3)))


def trunk(m, points, radii, color, roots=5, seed=1):
    r = random.Random(seed)
    m.tube(points, radii, 'bark', color, seg=14, flat=1)
    b, w = points[0], radii[0]
    for i in range(roots):
        a = TAU * i / roots + r.uniform(-.25, .25)
        c, s = math.cos(a), math.sin(a)
        m.tube([(b[0] + c * w * .35, b[1] + s * w * .35, .34), (b[0] + c * w * .95, b[1] + s * w * .95, .1), (b[0] + c * w * 2, b[1] + s * w * 2, -.03)], [w * .5, w * .46, w * .16], 'bark', color, seg=8)


def oak(name, seed, low, high, balls, bark='#ffffff'):
    @model(name=name)
    def _(m):
        trunk(m, [(0, 0, -.05), (.02, 0, .5), (.04, .01, 1.0), (.02, 0, 1.75)], [.2, .155, .14, .1], bark, 5, seed)
        m.tube([(.02, 0, 1.0), (-.18, -.04, 1.35), (-.42, -.05, 1.7)], [.09, .075, .05], 'bark', bark, seg=8)
        m.tube([(.03, 0, 1.05), (.22, .06, 1.38), (.46, .05, 1.72)], [.09, .075, .05], 'bark', bark, seg=8)
        crown(m, balls, low, high, seed=seed)


oak('oak_a', 3, '#3f8f4e', '#a5dc6c', [(0, 0, 2.3, .72), (-.56, -.08, 1.86, .54), (.58, -.02, 1.9, .55), (.05, -.42, 1.82, .5), (.06, .4, 1.95, .5), (.02, 0, 2.82, .46)])
oak('oak_b', 8, '#2f8660', '#83d080', [(0, 0, 2.35, .7), (-.46, -.16, 1.84, .54), (.48, .1, 1.86, .52), (.12, -.42, 1.95, .46), (-.1, .36, 2.05, .48), (-.06, 0, 2.98, .5), (0, 0, 3.4, .28)])
oak('oak_c', 13, '#6d9a3c', '#d3e26a', [(0, 0, 2.15, .74), (-.62, .04, 1.98, .52), (.6, -.08, 2.0, .56), (.0, -.45, 1.8, .48), (.2, .4, 2.1, .5), (.28, 0, 2.66, .46), (-.3, .02, 2.58, .44)])


def pine(name, seed, height, tiers, radius):
    @model(name=name)
    def _(m):
        r = random.Random(seed)
        trunk(m, [(0, 0, -.05), (0, 0, .5), (0, 0, height * .7)], [.17, .13, .06], '#d9bda6', 5, seed)
        for l in range(tiers):
            t = l / (tiers - 1)
            z = .95 + (height - 1.5) * t ** .92
            q = radius * (1 - t) ** .8 * .82 + radius * .2
            m.lathe([(q * .74, z - q * .1), (q * .5, z + q * .28), (.03, z + q * .8)], 'leafcore', mix('#1f5b4a', '#2f7c5c', t), 16, angle=180, ao=.55)
            n = max(8, round(15 - t * 6))
            for ring, (long, lift, tone) in enumerate([(1, 0, 0), (.8, .13, .22)]):
                for i in range(n):
                    a = TAU * (i + ring * .5 + l * .37) / n + r.uniform(-.06, .06)
                    d = Vector((math.cos(a), math.sin(a), 0))
                    p = d * q * .22 + Vector((0, 0, z + q * (.42 + lift)))
                    along = (d + Vector((0, 0, -.18))).normalized()
                    saw = lambda s: (math.sin(math.pi * min(1, s * .8 + .2)) ** .8) * (1 + .24 * (1 if int(s * 10) % 2 else -1) * (s < .95))
                    m.leaf(p, along, (0, 0, 1), q * long * r.uniform(.86, 1.02), q * .5 + .05, 'needles', mix('#2a7359', '#74c98c', min(1, t * .55 + tone + r.uniform(0, .2))), bend=.42, cup=-.24, n=9,
                           shape=saw, normals=tuple((d * .75 + Vector((0, 0, .75))).normalized()), ao=[min(1, .5 + .5 * (k // 3) / 9 + ring * .1) for k in range(30)])
        for i in range(6):
            a = TAU * i / 6
            d = Vector((math.cos(a), math.sin(a), 0))
            m.leaf((0, 0, height - .2), (d * .62 - Vector((0, 0, 1))).normalized(), d, .4, .2, 'needles', '#86d79a', bend=-.12, cup=-.1, n=4, normals=tuple((d + Vector((0, 0, .7))).normalized()))


pine('pine_a', 2, 3.6, 7, .98)
pine('pine_b', 6, 2.9, 6, .9)


def palm(name, seed, top):
    @model(name=name)
    def _(m):
        r = random.Random(seed)
        x, y, h = top
        n = 15
        for i in range(n):
            t = i / n
            p, q = Vector((x * t * t, y * t * t, h * t)), Vector((x * (t + 1 / n) ** 2, y * (t + 1 / n) ** 2, h * (t + 1 / n)))
            w = .15 - t * .055 + (.05 if i == 0 else 0)
            m.tube([tuple(p), tuple(q + (q - p) * .25)], [w * .9, w * 1.12], 'bark', '#f0d9bd' if i % 2 else '#dcc0a0', seg=12, round_=False)
        c = Vector((x, y, h + .06))
        m.ball(tuple(c), .13, 'bark', '#b99a72', 12)
        for i in range(11):
            a = TAU * i / 11 + seed
            d = Vector((math.cos(a), math.sin(a), 0))
            side = Vector((-d.y, d.x, 0))
            lift = r.uniform(.3, .75)
            rib = [c + d * (1.45 * s) + Vector((0, 0, lift * math.sin(s * 2.0) - s * s * .95)) for s in [k / 10 for k in range(11)]]
            m.tube([tuple(p) for p in rib[::2]], [.03, .026, .02, .015, .01, .005], 'plant', '#7fbb5a', seg=6, steps=10)
            for k in range(1, 11):
                s = k / 10
                along = (rib[k] - rib[k - 1]).normalized()
                w = .42 * math.sin(math.pi * min(1, s * .8 + .16)) ** .7
                for e in (-1, 1):
                    for half in (0, .5):
                        p = rib[k - 1].lerp(rib[k], half)
                        m.leaf(p, (side * e + along * .75 - Vector((0, 0, .25))).normalized(), (0, 0, 1), w + .08, .1, 'needles', mix('#3f9a58', '#a9df70', s * .7 + r.uniform(0, .3)), bend=.35, cup=.1, n=3,
                               normals=tuple((Vector((0, 0, 1)) + side * e * .3).normalized()), ao=.6 + s * .4)
        for i in range(4):
            a = TAU * i / 4 + 1
            m.ball((x + math.cos(a) * .15, y + math.sin(a) * .15, h - .03), (.105, .105, .115), 'paint', '#8b5a3a', 14)


palm('palm_a', 3, (.4, .1, 2.6))
palm('palm_b', 7, (-.34, -.15, 2.25))


@model()
def stump(m):
    m.lathe(spline([(.27, -.03), (.215, .05), (.185, .14), (.182, .27)], 12), 'bark', '#ffffff', 26, angle=180, wave=lambda a, t: 1 + .07 * math.sin(a * 5) * (1 - t))
    m.lathe([(.184, .262), (.186, .285), (.176, .297), (0, .299)], 'rings', '#ffffff', 26)
    for i in range(5):
        a = TAU * i / 5 + .3
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * .15, s * .15, .085), (c * .28, s * .28, .035), (c * .4, s * .4, -.03)], [.07, .05, .02], 'bark', '#ffffff', seg=9)


for n, s, size, col in [('rock_a', 11, (.44, .38, .34), '#cfd1dc'), ('rock_b', 23, (.54, .47, .46), '#c3c6d3'), ('rock_c', 37, (.36, .42, .27), '#dcd6d2'), ('boulder', 53, (.88, .78, .8), '#bfc3d1')]:
    def build(m, s=s, size=size, col=col):
        m.rock((0, 0, size[2] * .62), size, 'stone', col, s, 13, 4 if size[0] > .5 else 3)
        r = random.Random(s)
        m.rock((size[0] * .85, -size[1] * .45, size[2] * .14), tuple(q * .26 for q in size), 'stone', mix(col, '#ffffff', .2), s + 1, 9, 2)
        m.rock((-size[0] * .8, size[1] * .5, size[2] * .12), tuple(q * .2 for q in size), 'stone', col, s + 2, 9, 2)
        for i in range(12):
            a = r.uniform(0, TAU)
            p = (math.cos(a) * size[0] * .93, math.sin(a) * size[1] * .93, -.02)
            m.leaf(p, (math.cos(a) * .5, math.sin(a) * .5, 1), (math.cos(a), math.sin(a), .2), r.uniform(.1, .18), .035, 'plant', r.choice(['#7cc65f', '#96d86c']), bend=.4, n=3, normals=(0, 0, 1))
    model(name=n)(build)


@model()
def bush_a(m):
    crown(m, [(-.2, 0, .27, .31), (.22, -.05, .24, .27), (.04, .14, .3, .27)], '#3f8f4e', '#a5dc6c', .15, 120, 5)


@model()
def bush_b(m):
    crown(m, [(0, 0, .32, .36), (-.24, .04, .22, .22), (.25, -.04, .2, .22)], '#2f8660', '#8bd482', .15, 120, 9)
    for i in range(13):
        a = i * 2.4
        z = m.r.uniform(.05, .8)
        s = math.sqrt(1 - z * z)
        p = (math.cos(a) * s * .385, math.sin(a) * s * .385, .32 + z * .35)
        m.ball(p, .04, 'paint', '#e2453f' if i % 3 else '#f4715e', 10)


def flower(name, petal, tip, heart, n, long, wide, cup):
    @model(name=name)
    def _(m):
        for f in range(3):
            a = f * 2.1 + .4
            p = Vector((math.cos(a) * .13, math.sin(a) * .11, .21 + f * .05))
            m.tube([(p.x * .5, p.y * .5, 0), (p.x * .7, p.y * .75, p.z * .6), tuple(p)], [.011, .01, .008], 'plant', '#5fa84f', seg=6)
            for k in range(3):
                b = a + k * 2.1
                m.leaf((p.x * .55, p.y * .55, .01), (math.cos(b), math.sin(b), .8), (0, 0, 1), .13, .05, 'plant', '#74bd58', bend=.5, n=4)
            for ring, size in ((0, 1), (1, .7)):
                for k in range(n):
                    b = TAU * (k + ring * .5) / n + f
                    m.leaf(p + Vector((0, 0, ring * .008)), (math.cos(b), math.sin(b), cup + ring * .35), (0, 0, 1), long * size, wide * size, 'petal', petal if ring else tip, bend=.25 - cup * .2, cup=.18, n=4)
            m.ball((p.x, p.y, p.z + .014), (.02, .02, .015), 'matte', heart, 10)


flower('flower_a', '#ffffff', '#fff3ea', '#f7bd35', 7, .072, .042, .25)
flower('flower_b', '#ff9db0', '#f3738f', '#ffe9a0', 5, .075, .062, .5)
flower('flower_c', '#a9b7ff', '#7f92f2', '#ffe07a', 6, .07, .05, .35)


@model()
def tuft(m):
    for i in range(13):
        a = i * 2.4
        q = m.r.uniform(0, .07)
        m.leaf((math.cos(a) * q, math.sin(a) * q, -.01), (math.cos(a) * .55, math.sin(a) * .55, 1), (math.cos(a), math.sin(a), .1), m.r.uniform(.15, .27), .036, 'plant', mix('#5fb04f', '#a6e070', m.r.random()), bend=.45, n=4, normals=(0, 0, 1), ao=[.55 + .45 * (k // 3) / 4 for k in range(15)])


@model()
def reeds(m):
    for i in range(12):
        a = i * 2.4
        q = m.r.uniform(.02, .15)
        m.leaf((math.cos(a) * q, math.sin(a) * q, -.05), (math.cos(a) * .22, math.sin(a) * .22, 1), (math.cos(a), math.sin(a), .1), m.r.uniform(.6, .95), .045, 'plant', mix('#5a9e55', '#a5cf6d', m.r.random()), bend=.3, n=6, normals=(0, 0, 1))
        if i % 3 == 0:
            x, y, h = math.cos(a) * q * 1.4, math.sin(a) * q * 1.4, m.r.uniform(.75, 1)
            m.tube([(x * .7, y * .7, 0), (x, y, h)], .011, 'plant', '#8fb865', seg=6)
            m.tube([(x * .97, y * .97, h - .18), (x, y, h - .02)], .034, 'cloth', '#8a5a3a', seg=10)


@model()
def branch(m):
    m.tube([(-.28, 0, .04), (-.08, .01, .055), (.1, .03, .05), (.27, .02, .07)], [.036, .034, .028, .014], 'bark', '#e8cfb6', seg=8)
    m.tube([(.02, .02, .05), (.1, .11, .075), (.15, .21, .1)], [.02, .017, .009], 'bark', '#e8cfb6', seg=7)
    m.tube([(-.13, 0, .05), (-.1, -.09, .08), (-.05, -.16, .09)], [.018, .015, .008], 'bark', '#e8cfb6', seg=7)
    for p, d in [((.15, .2, .1), (.6, 1, .5)), ((.13, .16, .09), (-.8, .6, .4)), ((-.05, -.15, .09), (.8, -.8, .4))]:
        m.leaf(p, d, (0, 0, 1), .12, .07, 'leaves', '#86c95f', n=3)


@model()
def shell_a(m):
    def S(u, v):
        a = (u - .5) * 2.3
        rib = 1 + .035 * math.cos(u * TAU * 8)
        return (math.sin(a) * v * .13 * rib, (math.cos(a) * v - .5) * .17 * rib, .012 + .06 * math.sin(math.pi * min(1, v * .86 + .1)) * math.cos(a * .62) * rib)
    m.skin(S, (0, 1), (.02, 1), 'paint', nu=64, nv=14, paint=lambda p: mix('#fff0e4', '#f49a86', .5 + .5 * math.sin((p[0] ** 2 + (p[1] + .085) ** 2) ** .5 * 150)), angle=180)
    m.ball((0, -.082, .02), (.045, .02, .018), 'paint', '#f7c4b0', 12)


@model()
def shell_b(m):
    pts = []
    for i in range(46):
        t = i / 45
        a = t * TAU * 4
        q = .062 * (1 - t) ** .9 + .002
        pts.append((-.07 + t * .19, math.cos(a) * q, .062 + math.sin(a) * q - t * .02, .042 * (1 - t) ** .8 + .004))
    m.tube([p[:3] for p in pts], [p[3] for p in pts], 'paint', seg=10, steps=90, paint=lambda p: mix('#fff3de', '#e0a57d', .5 + .5 * math.sin(p[0] * 160)))


@model()
def log(m):
    m.lathe([(.108, -.24), (.112, -.1), (.108, .1), (.112, .24)], 'bark', '#ffffff', 20, at=(0, 0, .11), rot=(0, 90, 0))
    for s in (-1, 1):
        m.lathe([(.112, .235), (.1, .25), (0, .252)], 'rings', '#ffffff', 20, at=(0, 0, .11), rot=(0, 90 * s, 0))


@model()
def pebble(m):
    m.rock((0, 0, .1), (.17, .15, .12), 'stone', '#cfd1dc', 5, 11, 3)
    m.rock((.15, -.1, .05), (.08, .08, .06), 'stone', '#dcdde6', 6, 9, 2)


@model(False)
def bit_leaf(m):
    m.leaf((-.06, 0, 0), (1, 0, 0), (0, 0, 1), .13, .09, 'leaves', '#8ccf66', n=3, ao=1)


@model(False)
def bit_wood(m):
    m.box((0, 0, 0), (.05, .02, .014), 'wood', '#f0cf9b', .006)


@model(False)
def bit_stone(m):
    m.rock((0, 0, 0), (.055, .05, .045), 'stone', '#d5d6e0', 3, 8, 2, ao=1)


@model(False)
def bit_puff(m):
    for x, y, z, q in ((0, 0, 0, .085), (.045, .015, .01, .07), (-.04, .025, -.005, .072), (-.01, -.04, .015, .066), (.01, .01, .04, .068)):
        m.ball((x, y, z), q, 'puff', '#efe4cf', 14, ao=1)


@model(False)
def bit_drop(m):
    m.ball((0, 0, 0), (.035, .035, .05), 'water', '#dff6ff', 12, ao=1)


def cloud(name, seed, count):
    @model(False, name=name)
    def _(m):
        r = random.Random(seed)
        balls = []
        for i in range(count):
            x = (i - (count - 1) / 2) * .95
            e = 1 - abs(x) / (count * .56)
            balls.append((x, r.uniform(-.35, .35), .7 * e, .62 + e * .75))
            balls.append((x + r.uniform(-.3, .3), r.uniform(-.9, .9) * e, .35 * e, .5 + e * .5))
        for x, y, z, q in balls:
            m.ball((x, y, max(z, q * .32)), (q, q, q * .82), 'cloud', '#ffffff', 22, ao=1)


cloud('cloud_a', 3, 6)
cloud('cloud_b', 8, 4)


@model(False)
def hill(m):
    """A far hill, made once and used at any size."""
    def S(u, v):
        a, q = u * TAU, v
        w = 1 + .1 * math.sin(a * 3 + 1) + .06 * math.sin(a * 5)
        return (math.cos(a) * q * w, math.sin(a) * q * w, .5 * (math.cos(math.pi * q) + 1) / 2 * (1 + .1 * math.sin(a * 2)) - .01)
    m.skin(S, (0, 1), (1, .001), 'hill', nu=40, nv=14, angle=180, ao=1, paint=lambda p: mix('#6fb463', '#a5d878', min(1, p[2] * 2.2)))


@model(False)
def bit_foam(m):
    for x, y, q in ((0, 0, .15), (.13, .05, .1), (-.1, .09, .11), (-.04, -.12, .09), (.09, -.09, .07)):
        m.ball((x, y, 0), (q, q, q * .28), 'puff', '#ffffff', 14, ao=1)


@model()
def weed_a(m):
    """A dandelion: jagged leaves flat on the ground, a yellow head and one that has gone to seed."""
    saw = lambda s: (math.sin(math.pi * min(1, s * .82 + .12)) ** .7) * (1 + .38 * (1 if int(s * 9) % 2 else -1) * (s < .9))
    for i in range(11):
        a = i * 2.4
        m.leaf((math.cos(a) * .02, math.sin(a) * .02, .015), (math.cos(a), math.sin(a), .55 + .4 * (i % 3 == 0)), (0, 0, 1), m.r.uniform(.24, .34), .1, 'needles', mix('#4f9a3f', '#93cf55', m.r.random()), bend=.5, cup=.15, n=9, shape=saw, normals=(0, 0, 1))
    for x, y, h, old in ((.03, -.02, .3, 0), (-.08, .05, .24, 0), (.1, .08, .36, 1)):
        m.tube([(x * .2, y * .2, 0), (x * .8, y * .8, h * .6), (x, y, h)], .009, 'plant', '#9ccb6a', seg=7)
        if old:
            m.ball((x, y, h + .045), (.055, .055, .055), 'puff', '#f6f3e8', 14, ao=1)
            continue
        for ring, (q, up) in enumerate(((.062, .25), (.05, .7), (.034, 1.5))):
            for k in range(12):
                b = TAU * (k + ring * .5) / 12
                m.leaf((x, y, h + ring * .006), (math.cos(b), math.sin(b), up), (0, 0, 1), q, .022, 'petal', mix('#f5b921', '#ffe25a', ring / 2), bend=.1, n=3, normals=(0, 0, 1))


@model()
def weed_b(m):
    """Broad leaves in a thick clump."""
    for ring, (n, long, up) in enumerate(((9, .3, .5), (7, .27, 1.1), (5, .22, 2.4))):
        for k in range(n):
            a = TAU * (k + ring * .5) / n + m.r.uniform(-.15, .15)
            d = Vector((math.cos(a), math.sin(a), up)).normalized()
            m.leaf((math.cos(a) * .015, math.sin(a) * .015, 0), tuple(d), (0, 0, 1), long * m.r.uniform(.9, 1.12), .125, 'leaves', mix('#3f8a45', '#8fd05a', ring * .35 + m.r.uniform(0, .3)), bend=.5, cup=.22, n=7, normals=(math.cos(a) * .3, math.sin(a) * .3, 1))


@model()
def weed_c(m):
    """Tall stalks with a purple brush on top."""
    for i in range(4):
        a = i * 2.1 + .5
        x, y, h = math.cos(a) * .1, math.sin(a) * .09, .34 + .09 * (i % 3)
        m.tube([(x * .3, y * .3, 0), (x * .8, y * .8, h * .55), (x, y, h)], [.014, .012, .01], 'plant', '#7cab58', seg=7)
        for k in range(5):
            b = a + k * 2.4
            z = .04 + k * h * .16
            m.leaf((x * z / h, y * z / h, z), (math.cos(b), math.sin(b), .7), (0, 0, 1), .16 - k * .015, .05, 'needles', mix('#558f4c', '#9ccb62', m.r.random()), bend=.45, cup=.1, n=6, normals=(0, 0, 1))
        m.ball((x, y, h + .012), (.032, .032, .034), 'plant', '#6b9a4e', 12)
        for k in range(16):
            b = k * 2.4
            t = k / 16
            m.leaf((x, y, h + .025), (math.cos(b) * (1 - t * .8), math.sin(b) * (1 - t * .8), .9 + t), (math.cos(b), math.sin(b), 0), .075, .016, 'petal', mix('#a45cc4', '#e08be0', t), bend=.15, n=3, normals=(0, 0, 1))


@model()
def sapling(m):
    m.ball((0, 0, .0), (.17, .17, .055), 'matte', '#8a5f45', 18)
    m.tube([(0, 0, 0), (.012, .005, .16), (0, 0, .36)], [.022, .018, .012], 'bark', '#e2c3a4', seg=9)
    crown(m, [(0, 0, .44, .14), (-.075, .0, .37, .085), (.08, .015, .36, .08)], '#4b9c4c', '#b4e36f', .085, 1500, 4)


@model()
def pine_sapling(m):
    m.ball((0, 0, .0), (.17, .17, .055), 'matte', '#8a5f45', 18)
    m.tube([(0, 0, 0), (0, 0, .4)], [.022, .01], 'bark', '#d9bda6', seg=9)
    for l, (z, q) in enumerate(((.16, .2), (.27, .155), (.37, .11), (.46, .07))):
        m.lathe([(q * .6, z - .01), (.012, z + q * .7)], 'leafcore', '#2c7356', 12, angle=180, ao=.6)
        for k in range(11 - l):
            a = TAU * (k + l * .5) / (11 - l)
            d = Vector((math.cos(a), math.sin(a), 0))
            m.leaf((0, 0, z + q * .55), (d.x, d.y, -.35), (0, 0, 1), q * 1.12, q * .62, 'needles', mix('#2f7f60', '#86d79a', l / 4 + m.r.uniform(0, .2)), bend=.3, cup=-.2, n=5, normals=tuple((d * .7 + Vector((0, 0, .7))).normalized()))


@model()
def sap(m):
    """A lump of golden sap on a bit of bark."""
    m.box((0, 0, .02), (.13, .1, .018), 'bark', '#c9a184', .014, 3, puff=.01)
    m.lathe(spline([(.0, .02), (.085, .03), (.1, .075), (.075, .135), (.03, .19), (.001, .225)], 18), 'gloss', '#f0951f', 26, angle=180)
    m.ball((.085, -.035, .05), (.036, .036, .034), 'gloss', '#f7ae3a', 16)
    m.ball((-.03, -.07, .12), (.014, .01, .024), 'glow', '#fff0c0', 10, ao=1)
