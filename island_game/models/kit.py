"""Shapes for the game's models, and the GLB files they are written to.

Measures are metres. x is right, y is away from the camera and z is up, as in Blender. In the game that is x, z and y.
A colour is a tint over the material's texture, which the game looks up by the material's name.
"""
import json, math, os, random, struct
import numpy as np
from mathutils import Euler, Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

TAU = math.pi * 2


def rgb(color):
    if not isinstance(color, str):
        return np.array(color, float)
    c = np.array([int(color[i:i + 2], 16) / 255 for i in (1, 3, 5)])
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def mix(a, b, t):
    return rgb(a) * (1 - t) + rgb(b) * t


def spline(points, n):
    """A smooth line through points of any width, at n + 1 even steps."""
    p = np.array(points, float)
    if len(p) == 2:
        return np.array([p[0] + (p[1] - p[0]) * i / n for i in range(n + 1)])
    e = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(n + 1):
        t = i / n * (len(p) - 1)
        k = min(int(t), len(p) - 2)
        f = t - k
        a, b, c, d = e[k:k + 4]
        out.append(.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3))
    return np.array(out)


def soft(profile, r, n=3, closed=False):
    """Rounds the corners of an outline."""
    p = [np.array(q, float) for q in profile]
    out = []
    for i, q in enumerate(p):
        if not closed and i in (0, len(p) - 1):
            out.append(q)
            continue
        a, b = p[i - 1] - q, p[(i + 1) % len(p)] - q
        la, lb = np.linalg.norm(a), np.linalg.norm(b)
        k = min(r, la * .48, lb * .48)
        s, e = q + a / la * k, q + b / lb * k
        for j in range(n + 1):
            t = j / n
            out.append((1 - t) ** 2 * s + 2 * t * (1 - t) * q + t * t * e)
    return out


class Model:
    def __init__(self, name, grounded=True, seed=1, reach=None):
        self.name, self.grounded, self.reach = name, grounded, reach
        self.r = random.Random(name + str(seed))
        self.parts = []
        self.seg = 2
        self.fine = 1
        self.stack = [Matrix.Identity(4)]

    def at(self, pos=(0, 0, 0), rot=(0, 0, 0), scale=1):
        """Everything made inside "with m.at(...)" is moved along."""
        model = self
        s = scale if hasattr(scale, '__len__') else (scale,) * 3
        m = Matrix.LocRotScale(Vector(pos), Euler([math.radians(a) for a in rot]), Vector(s))

        class Place:
            def __enter__(self):
                model.stack.append(model.stack[-1] @ m)

            def __exit__(self, *_):
                model.stack.pop()
        return Place()

    # Everything ends up here: corners of triangles, three by three.
    def add(self, V, F, mat, color='#ffffff', uv=None, angle=42, at=(0, 0, 0), rot=(0, 0, 0), scale=1, normals=None, ao=None, paint=None, grain=None):
        V = np.array(V, float).reshape(-1, 3)
        if uv is None:
            uv = self.project(V, F, grain)
        s = scale if hasattr(scale, '__len__') else (scale,) * 3
        m = self.stack[-1] @ Matrix.LocRotScale(Vector(at), Euler([math.radians(a) for a in rot]), Vector(s))
        M = np.array(m)
        W = V @ M[:3, :3].T + M[:3, 3]
        flip = np.linalg.det(M[:3, :3]) < 0
        tri, tuv = [], []
        for f, u in zip(F, uv):
            for k in range(1, len(f) - 1):
                o = (0, k + 1, k) if flip else (0, k, k + 1)
                tri.append([f[i] for i in o])
                tuv.append([u[i] for i in o])
        T, U = np.array(tri), np.array(tuv, float).reshape(-1, 3, 2)
        a, b, c = W[T[:, 0]], W[T[:, 1]], W[T[:, 2]]
        n = np.cross(b - a, c - a)
        size = np.linalg.norm(n, axis=1)
        keep = size > 1e-10
        T, U, n, size = T[keep], U[keep], n[keep], size[keep]
        unit = n / size[:, None]
        if normals is not None:
            N = (np.array(normals, float) @ np.linalg.inv(M[:3, :3]))[T]
        else:
            # Corners in one place count as one, or a seam would show.
            _, same = np.unique(np.round(W, 5), axis=0, return_inverse=True)
            S = same.reshape(-1)[T]
            if angle >= 180:
                total = np.zeros((S.max() + 1, 3))
                for k in range(3):
                    np.add.at(total, S[:, k], n)
                N = total[S]
            else:
                cos = math.cos(math.radians(angle))
                around = [[] for _ in range(S.max() + 1)]
                for i, t in enumerate(S.tolist()):
                    for v in t:
                        around[v].append(i)
                N = np.zeros((len(S), 3, 3))
                for v, faces in enumerate(around):
                    if not faces:
                        continue
                    faces = np.array(faces)
                    near = unit[faces] @ unit[faces].T > cos
                    sums = near @ n[faces]
                    for f, total in zip(faces, sums):
                        N[f][S[f] == v] = total
        N = N / np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-9)
        C = np.tile(rgb(color), (len(W), 1)) if paint is None else np.array([rgb(paint(p)) for p in V])
        A = None if ao is None else np.full(len(W), ao, float) if np.isscalar(ao) else np.array(ao, float)
        self.parts.append((mat, W[T].reshape(-1, 3), N.reshape(-1, 3), U.reshape(-1, 2), C[T].reshape(-1, 3), None if A is None else A[T].reshape(-1)))
        return self

    def project(self, V, F, grain=None):
        """Texture places in metres, seen from whichever side a face is on, with the grain along the longest side."""
        span = V.max(0) - V.min(0)
        g = int(np.argmax(span)) if grain is None else grain
        ox, oy = self.r.random() * 3, self.r.random() * 3
        out = []
        for f in F:
            p = V[list(f)]
            n = np.abs(np.cross(p[1] - p[0], p[2] - p[0]) + (np.cross(p[2] - p[0], p[3] - p[0]) if len(f) > 3 else 0))
            axis = int(np.argmax(n))
            left = [i for i in range(3) if i != axis]
            v = g if g in left else left[1]
            u = left[0] if left[1] == v else left[1]
            out.append([(q[u] + ox, q[v] + oy) for q in p])
        return out

    def box(self, c, h, mat, color='#ffffff', r=.02, seg=None, puff=0, cell=.55, **k):
        """A box with round edges. c is its middle and h its half size. A puff makes a cushion of it."""
        seg = seg or self.seg
        h = np.array(h, float)
        r = min(r, *(h * .98))
        inner = h - r
        lines = []
        for a in range(3):
            n = max(1, min(14, math.ceil(2 * inner[a] / (cell if not puff else min(cell, h.max() / 4)))))
            arc = [math.tan(math.pi / 4 * i / seg) * r for i in range(seg, 0, -1)]
            lines.append([-inner[a] - q for q in arc] + [-inner[a] + 2 * inner[a] * i / n for i in range(n + 1)] + [inner[a] + q for q in arc[::-1]])
        V, F = [], []
        for a in range(3):
            u, v = (a + 1) % 3, (a + 2) % 3
            for s in (-1, 1):
                o = len(V)
                for y in lines[v]:
                    for x in lines[u]:
                        q = np.zeros(3)
                        q[a], q[u], q[v] = s * h[a], x, y
                        i = np.clip(q, -inner, inner)
                        d = q - i
                        d /= np.linalg.norm(d)
                        p = i + d * r
                        if puff:
                            e = [1 - (p[j] / h[j]) ** 2 for j in range(3)]
                            p = p + np.array([puff * d[j] * max(0, e[(j + 1) % 3]) * max(0, e[(j + 2) % 3]) for j in range(3)])
                        V.append(p)
                w = len(lines[u])
                for y in range(len(lines[v]) - 1):
                    for x in range(w - 1):
                        q = [o + y * w + x, o + y * w + x + 1, o + (y + 1) * w + x + 1, o + (y + 1) * w + x]
                        F.append(q if s > 0 else q[::-1])
        k.setdefault('angle', 180)
        return self.add(V, F, mat, color, at=c, **k)

    def lathe(self, profile, mat, color='#ffffff', seg=24, angle=42, turns=None, wave=None, **k):
        """Turns an outline of (radius, height) round. It goes up on the outside."""
        seg = seg * self.fine if seg > 8 else seg
        p = [np.array(q, float) for q in profile]
        V, F, uv = [], [], []
        along = [0]
        for a, b in zip(p, p[1:]):
            along.append(along[-1] + np.linalg.norm(b - a))
        big = max(q[0] for q in p)
        for i, q in enumerate(p):
            for j in range(seg):
                a = TAU * j / seg
                rr = q[0] * (wave(a, i / (len(p) - 1)) if wave else 1)
                V.append((math.cos(a) * rr, math.sin(a) * rr, q[1]))
        ring = max(1, round(TAU * big)) if turns is None else turns
        for i in range(len(p) - 1):
            for j in range(seg):
                a, b = i * seg + j, i * seg + (j + 1) % seg
                F.append((a, b, b + seg, a + seg))
                uv.append([(ring * j / seg, along[i]), (ring * (j + 1) / seg, along[i]), (ring * (j + 1) / seg, along[i + 1]), (ring * j / seg, along[i + 1])])
        return self.add(V, F, mat, color, uv=uv, angle=angle, **k)

    def drum(self, c, r, h, mat, color='#ffffff', edge=.02, top=None, seg=24, **k):
        """A round thing with a flat top: radius r, height h, standing on c."""
        t = r if top is None else top
        return self.lathe(soft([(0, 0), (r, 0), (t, h), (0, h)], edge), mat, color, seg, at=c, **k)

    def ball(self, c, r, mat, color='#ffffff', seg=20, **k):
        s = r if hasattr(r, '__len__') else (r,) * 3
        rows = max(6, seg // 2) * self.fine
        p = [(math.sin(math.pi * i / rows), -math.cos(math.pi * i / rows)) for i in range(rows + 1)]
        p[0], p[-1] = (0, -1), (0, 1)
        k.setdefault('angle', 180)
        return self.lathe(p, mat, color, seg, at=c, scale=s, **k)

    def ring(self, c, r, thick, mat, color='#ffffff', rot=(0, 0, 0), seg=28, tall=None, **k):
        t = tall or thick
        p = [(r + math.cos(a) * thick, math.sin(a) * t) for a in [TAU * i / (10 * self.fine) - math.pi / 2 for i in range(10 * self.fine + 1)]]
        return self.lathe(p, mat, color, seg, angle=180, at=c, rot=rot, **k)

    def tube(self, points, radius, mat, color='#ffffff', seg=10, steps=None, flat=1, round_=True, up=(0, 0, 1), close=False, **k):
        """A pipe through points. radius is one number or one for each point; flat squeezes it upright."""
        n = (steps or (1 if len(points) == 2 else (len(points) - 1) * 5)) * self.fine
        seg = seg * self.fine if seg > 4 else seg
        rr = radius if hasattr(radius, '__len__') else [radius] * len(points)
        s = spline([(*p, q) for p, q in zip(points, rr)], max(n, len(points) - 1) if len(points) > 2 else max(n, 1))
        P, R = s[:, :3], np.maximum(s[:, 3], 1e-4)
        T = np.gradient(P, axis=0)
        T /= np.linalg.norm(T, axis=1, keepdims=True)
        u = np.array(up, float)
        if abs(T[0] @ u) > .9:
            u = np.array((0, 1, 0), float)
        rows = []
        run = 0
        for i in range(len(P)):
            if i:
                run += np.linalg.norm(P[i] - P[i - 1])
            side = np.cross(T[i], u)
            side /= np.linalg.norm(side)
            u = np.cross(side, T[i])
            rows.append((P[i], R[i], side, u.copy(), run))
        if round_ and not close:
            def cap(row, t, sign):
                p, r, a, b, v = row
                return [(p + t * sign * r * math.sin(q), r * math.cos(q), a, b, v + sign * r * math.sin(q)) for q in [math.pi / 2 * (.999 if i == 0 else 1 - i / (3 * self.fine)) for i in range(3 * self.fine)]]
            rows = cap(rows[0], T[0], -1) + rows + cap(rows[-1], T[-1], 1)[::-1]
        V, F, uv = [], [], []
        big = R.max() * TAU
        for p, r, a, b, v in rows:
            for j in range(seg):
                q = TAU * j / seg
                V.append(p + a * math.cos(q) * r + b * math.sin(q) * r * flat)
        for i in range(len(rows) - 1):
            for j in range(seg):
                a, b = i * seg + j, i * seg + (j + 1) % seg
                F.append((b, a, a + seg, b + seg))
                uv.append([(big * (j + 1) / seg, rows[i][4]), (big * j / seg, rows[i][4]), (big * j / seg, rows[i + 1][4]), (big * (j + 1) / seg, rows[i + 1][4])])
        if not round_ and not close:
            F.append(tuple(range(seg))); uv.append([(V[j][0], V[j][1]) for j in range(seg)])
            o = (len(rows) - 1) * seg
            F.append(tuple(range(o, o + seg))[::-1]); uv.append([(V[o + j][0], V[o + j][1]) for j in range(seg)][::-1])
        k.setdefault('angle', 180 if round_ else 50)
        return self.add(V, F, mat, color, uv=uv, **k)

    def plate(self, outline, depth, mat, color='#ffffff', edge=.01, **k):
        """A flat shape cut out of a board: an outline of (x, z), going round against the clock, as thick as depth."""
        p = np.array(outline, float)
        def inset(d):
            out = []
            for i in range(len(p)):
                a, b = p[i] - p[i - 1], p[(i + 1) % len(p)] - p[i]
                na, nb = np.array((-a[1], a[0])) / np.linalg.norm(a), np.array((-b[1], b[0])) / np.linalg.norm(b)
                m = na + nb
                m /= max(np.linalg.norm(m), 1e-6)
                out.append(p[i] + m * d / max(m @ na, .5))
            return out
        h = depth / 2
        rows = [(edge, -h), (edge * .3, -h + edge * .3), (0, -h + edge), (0, h - edge), (edge * .3, h - edge * .3), (edge, h)]
        V, F, n = [], [], len(p)
        for d, y in rows:
            V += [(q[0], y, q[1]) for q in inset(d)]
        for i in range(len(rows) - 1):
            for j in range(n):
                a, b = i * n + j, i * n + (j + 1) % n
                F.append((a, b, b + n, a + n))
        from mathutils.geometry import tessellate_polygon
        flat = [Vector((q[0], q[1], 0)) for q in p]
        for t in tessellate_polygon([flat]):
            t = list(t)
            x = (flat[t[1]] - flat[t[0]]).cross(flat[t[2]] - flat[t[0]]).z
            t = t if x > 0 else t[::-1]
            F.append(tuple(t))
            F.append(tuple((len(rows) - 1) * n + i for i in t[::-1]))
        k.setdefault('angle', 50)
        return self.add(V, F, mat, color, **k)

    def skin(self, S, u, v, mat, color='#ffffff', nu=24, nv=24, wrap=False, out=0, thick=0, **k):
        """A surface from a function of two numbers. With a thickness it gets a rim, such as a window in a car."""
        nu, nv = nu * self.fine, nv * self.fine
        U = [u[0] + (u[1] - u[0]) * i / nu for i in range(nu + 1)]
        W = [v[0] + (v[1] - v[0]) * i / nv for i in range(nv + 1)]
        P = np.array([[S(a, b) for a in U] for b in W], float)
        if out or thick:
            du = np.gradient(P, axis=1)
            dv = np.gradient(P, axis=0)
            n = np.cross(du, dv)
            n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-9)
            base, P = P, P + n * out
        V = P.reshape(-1, 3).tolist()
        w = nu + 1
        F, uv = [], []
        lu = np.linalg.norm(np.diff(P, axis=1), axis=2).sum(1).max() / nu
        lv = np.linalg.norm(np.diff(P, axis=0), axis=2).sum(0).max() / nv
        for j in range(nv):
            for i in range(nu):
                F.append((j * w + i, j * w + i + 1, (j + 1) * w + i + 1, (j + 1) * w + i))
                uv.append([(i * lu, j * lv), ((i + 1) * lu, j * lv), ((i + 1) * lu, (j + 1) * lv), (i * lu, (j + 1) * lv)])
        if thick:
            edge = [(0, i) for i in range(nu)] + [(j, nu) for j in range(nv)] + [(nv, i) for i in range(nu, 0, -1)] + [(j, 0) for j in range(nv, 0, -1)]
            o = len(V)
            V += [(P[j, i] - n[j, i] * thick).tolist() for j, i in edge]
            V += [P[j, i].tolist() for j, i in edge]
            m = len(edge)
            for i in range(m):
                a, b = o + i, o + (i + 1) % m
                F.append((a, b, b + m, a + m)); uv.append([(0, 0), (.1, 0), (.1, .1), (0, .1)])
        return self.add(V, F, mat, color, uv=uv, **k)

    def leaf(self, at, along, up, long, wide, mat, color, bend=.25, cup=.15, n=4, shape=None, normals=None, ao=.9, both=False):
        """One leaf, petal or blade: from a point, along a direction, drooping by bend."""
        a = Vector(along).normalized()
        s = a.cross(Vector(up))
        s = s.normalized() if s.length > 1e-4 else Vector((1, 0, 0))
        b = s.cross(a)
        V, F, uv = [], [], []
        shape = shape or (lambda t: math.sin(math.pi * min(1, t * .93 + .07) ** .75))
        for i in range(n + 1):
            t = i / n
            mid = Vector(at) + a * long * t - b * long * bend * t * t
            w = wide * max(shape(t), .02) * .5
            for x in (-1, 0, 1):
                V.append(mid + s * x * w + b * (abs(x) * w * cup * 2))
        for i in range(n):
            for x in range(2):
                q = i * 3 + x
                F.append((q, q + 1, q + 4, q + 3))
                uv.append([(x / 2, i / n), ((x + 1) / 2, i / n), ((x + 1) / 2, (i + 1) / n), (x / 2, (i + 1) / n)])
        N = None if normals is None else [normals] * len(V)
        self.add(V, F, mat, color, uv=uv, angle=180, normals=N, ao=ao)
        if both:
            self.add(V, [f[::-1] for f in F], mat, color, uv=[u[::-1] for u in uv], angle=180, normals=N if N else None, ao=ao if np.isscalar(ao) else ao)
        return self

    def card(self, center, normal, size, mat, color, spin=0, dome=.16, normals=None, ao=.9, aspect=1.0):
        """A slightly domed 3x3 painterly foliage cluster card mapped 0..1, avoiding flat edge-on slices."""
        n = Vector(normal).normalized()
        ref = Vector((0, 0, 1)) if abs(n.z) < .92 else Vector((1, 0, 0))
        u0 = n.cross(ref).normalized()
        v0 = n.cross(u0).normalized()
        cs, sn = math.cos(spin), math.sin(spin)
        u = u0 * cs + v0 * sn
        v = -u0 * sn + v0 * cs
        c = Vector(center)
        hw, hh = size * .5, size * .5 * aspect
        V, F, uv = [], [], []
        for j in range(3):
            ty = j / 2
            y = (ty - .5) * 2
            for i in range(3):
                tx = i / 2
                x = (tx - .5) * 2
                lift = (1 - (x * x + y * y) * .5) * size * dome
                V.append(c + u * (x * hw) + v * (y * hh) + n * lift)
        for j in range(2):
            for i in range(2):
                q = j * 3 + i
                F.append((q, q + 1, q + 4, q + 3))
                uv.append([(i / 2, j / 2), ((i + 1) / 2, j / 2), ((i + 1) / 2, (j + 1) / 2), (i / 2, (j + 1) / 2)])
        N = [tuple(n)] * 9 if normals is None else [normals] * 9 if len(normals) == 3 and not hasattr(normals[0], '__len__') else normals
        return self.add(V, F, mat, color, uv=uv, angle=180, normals=N, ao=ao)

    def rock(self, c, size, mat, color, seed, cuts=11, sub=3, rough=.05, **k):
        """A stone with flat sides and worn edges."""
        import bmesh
        b = bmesh.new()
        bmesh.ops.create_icosphere(b, subdivisions=sub, radius=1)
        r = random.Random(seed)
        planes = []
        for _ in range(cuts):
            n = Vector((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-.5, 1))).normalized()
            planes.append((n, r.uniform(.68, .86)))
        off = Vector((seed * 3.1, seed * 1.7, 0))
        V = []
        for v in b.verts:
            p = v.co.copy()
            for n, d in planes:
                o = p.dot(n) - d
                if o > -.05:
                    p -= n * (max(o, 0) * .9 + max(0, .05 - abs(o)) * .25)
            p *= 1 + noise.noise(p * 2.2 + off) * rough
            V.append((p.x * size[0], p.y * size[1], p.z * size[2]))
        F = [[v.index for v in f.verts] for f in b.faces]
        b.free()
        k.setdefault('angle', 180)
        return self.add(V, F, mat, color, at=c, **k)

    # Writing it down.

    def finish(self, folder):
        P = np.concatenate([p[1] for p in self.parts])
        N = np.concatenate([p[2] for p in self.parts])
        U = np.concatenate([p[3] for p in self.parts])
        C = np.concatenate([p[4] for p in self.parts])
        A = np.concatenate([np.full(len(p[1]), np.nan) if p[5] is None else p[5] for p in self.parts])
        self.shade(P, N, A)
        mats = sorted({p[0] for p in self.parts})
        which = np.concatenate([np.full(len(p[1]), mats.index(p[0])) for p in self.parts])
        prims, views, accessors, blob = [], [], [], bytearray()

        def put(data, kind, comp, target, norm=False, box=False):
            while len(blob) % 4:
                blob.append(0)
            views.append({'buffer': 0, 'byteOffset': len(blob), 'byteLength': data.nbytes, 'target': target})
            blob.extend(data.tobytes())
            a = {'bufferView': len(views) - 1, 'componentType': comp, 'count': len(data), 'type': kind}
            if norm:
                a['normalized'] = True
            if box:
                a['min'], a['max'] = data.min(0).tolist(), data.max(0).tolist()
            accessors.append(a)
            return len(accessors) - 1

        total = 0
        for i in range(len(mats)):
            pick = which == i
            rows = np.hstack([P[pick], N[pick], U[pick], C[pick], A[pick][:, None]])
            key = np.round(rows / np.array([2e-5] * 3 + [.004] * 3 + [2e-4] * 2 + [.002] * 4)).astype(np.int64)
            _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
            q = rows[first]
            index = back.reshape(-1)
            p, n = q[:, :3], q[:, 3:6]
            # glTF has y up and looks along -z.
            p = np.stack([p[:, 0], p[:, 2], -p[:, 1]], 1).astype('<f4')
            n = np.stack([n[:, 0], n[:, 2], -n[:, 1]], 1).astype('<f4')
            col = (np.clip(q[:, 8:12], 0, 1) * 65535).round().astype('<u2')
            wide = len(q) > 65535
            prims.append({'attributes': {'POSITION': put(p, 'VEC3', 5126, 34962, box=True), 'NORMAL': put(n, 'VEC3', 5126, 34962),
                                         'TEXCOORD_0': put(q[:, 6:8].astype('<f4'), 'VEC2', 5126, 34962), 'COLOR_0': put(col, 'VEC4', 5123, 34962, True)},
                          'indices': put(index.astype('<u4' if wide else '<u2').reshape(-1, 1), 'SCALAR', 5125 if wide else 5123, 34963), 'material': i})
            total += len(index) // 3
        text = {'asset': {'version': '2.0', 'generator': 'Heirloom Island models'}, 'scene': 0, 'scenes': [{'nodes': [0]}],
                'nodes': [{'mesh': 0, 'name': self.name}], 'meshes': [{'name': self.name, 'primitives': prims}],
                'materials': [{'name': n, 'pbrMetallicRoughness': {'metallicFactor': 0, 'roughnessFactor': .8}} for n in mats],
                'buffers': [{'byteLength': len(blob)}], 'bufferViews': views, 'accessors': accessors}
        j = json.dumps(text, separators=(',', ':')).encode()
        j += b' ' * (-len(j) % 4)
        while len(blob) % 4:
            blob.append(0)
        with open(os.path.join(folder, self.name + '.glb'), 'wb') as f:
            f.write(struct.pack('<4sII', b'glTF', 2, 28 + len(j) + len(blob)))
            f.write(struct.pack('<I4s', len(j), b'JSON') + j)
            f.write(struct.pack('<I4s', len(blob), b'BIN\0') + bytes(blob))
        size = P.max(0) - P.min(0)
        print(f'GLB {self.name} {total} triangles {size[0]:.2f} x {size[2]:.2f} x {size[1]:.2f}')

    def shade(self, P, N, A):
        """How much light reaches each corner, by looking around from it."""
        need = np.isnan(A)
        if not need.any():
            return
        reach = self.reach or float(np.clip(np.linalg.norm(P.max(0) - P.min(0)) * .3, .08, 1.1))
        tree = BVHTree.FromPolygons(P.tolist(), [(i, i + 1, i + 2) for i in range(0, len(P), 3)])
        rays = []
        for i in range(18):
            y = (i + .5) / 18
            a = i * 2.39996
            rays.append((math.cos(a) * math.sqrt(y), math.sin(a) * math.sqrt(y), math.sqrt(1 - y)))
        rays = np.array(rays)
        ids = np.nonzero(need)[0]
        key = np.round(np.hstack([P[ids] / 5e-4, N[ids] / .05])).astype(np.int64)
        _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
        got = np.zeros(len(first))
        for g, i in enumerate(ids[first]):
            n = N[i]
            t = np.cross(n, (0, 0, 1) if abs(n[2]) < .9 else (1, 0, 0))
            t /= np.linalg.norm(t)
            b = np.cross(n, t)
            start = P[i] + n * .002
            closed = 0
            for d in rays @ np.array([t, b, n]):
                far = reach
                if self.grounded and d[2] < -1e-3:
                    far = min(far, max(0, -start[2] / d[2]))
                hit = tree.ray_cast(Vector(start), Vector(d), far)
                if hit[0] is not None:
                    far = hit[3]
                closed += (1 - far / reach) ** 1.0
            got[g] = 1 - closed / len(rays)
        A[ids] = np.clip(got[back.reshape(-1)] * 1.08, 0, 1)


ALL = {}


def model(grounded=True, name=None, **k):
    def wrap(f):
        n = name or f.__name__
        def make():
            m = Model(n, grounded, **k)
            f(m)
            return m
        ALL[n] = make
        return f
    return wrap
