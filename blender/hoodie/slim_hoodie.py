"""
slim_hoodie.py  --  targeted slimming of the FDFD hoodie (no rebuild)

Keeps: mesh topology, vertex groups / skin weights, UVs, vertex colours,
       materials, zipper meshes, armature.
Moves: existing vertices only, through smooth functions of position, so the
       triangle-soup mesh (no shared verts) can never tear open at a seam.

Three tweaks
  1. TORSO    : narrower in X, slightly shallower in Y, chest -> waist.
                Sides drop straight from the shoulders (armpit line).
  2. SLEEVES  : thinned toward the arm axis; wrist cuff rings fitted to the
                wrist / hand opening so cuffs hug; sleeve above hangs looser.
  3. WAISTBAND: hem loops pulled in onto a snug hip outline (from trousers),
                torso fabric above overhangs the band slightly.
Zipper meshes ride the hoodie's front surface; custom normals are carried
through the same warp so the shading keeps its authored look.

Run inside Blender 4.x:
    blender -b FDFD_Hoodie_Targeted.blend -P slim_hoodie.py -- --out slim.blend --glb slim.glb
or with the bpy module:
    python slim_hoodie.py -- --blend FDFD_Hoodie_Targeted.blend --out slim.blend --glb slim.glb
"""
import sys
import numpy as np
import bpy
bpy.app.version_string  # force bpy module init before mathutils is imported
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

# ----------------------------------------------------------------------------
# PARAMETERS  (metres, rest / T-pose world space; +Y = back, -Y = front)
# ----------------------------------------------------------------------------
HOODIE, BODY, ARMATURE = "Polyfork_Hoodie", "Superhero_Female", "Armature"
ZIPPERS = ["Center zipper placket", "Metal zipper track", "Zipper pull"]

# --- 1. torso: multipliers vs height (np.interp; clamps outside the range) ---
YC = 0.043                                   # torso depth centre (about hips)
# Band (z <= 0.962): inner faces of its thick rib bars already sit on the hips front/back,
# so depth is left alone there; only the side flare is pulled in. The torso fabric above
# is then a touch wider than the band (slight overhang) and slims toward the waist.
TORSO_Z  = [0.871, 0.925, 0.935, 0.953, 0.962, 0.990, 1.04, 1.12, 1.21, 1.30, 1.35]
TORSO_SX = [0.876, 0.876, 0.860, 0.800, 0.800, 0.888, 0.888, 0.896, 0.939, 0.970, 1.00]   # width  (X)
TORSO_SY = [1.000, 1.000, 1.000, 1.000, 1.000, 0.985, 0.965, 0.940, 0.945, 0.970, 1.00]   # depth  (Y)
TORSO_X_MASK = (0.25, 0.30)                  # |x| fade-out so sleeves are untouched

# --- 3. waistband: snug hip outline (ellipse) and gap ------------------------
HIP_CY = 0.042                                 # hip centre (y)
HIP_GAP = 0.009                                # band never closer than this to the hips
HIP_Z = (0.86, 0.965)                         # trouser band used for the hip outline
BAND_BLEND = (0.962, 0.990)                    # hip floor fades out above the band

# --- 2. sleeves ---------------------------------------------------------------
ARM_Z = 1.418                                  # arm axis height (bone)
RING_CY = 0.045                                # original ring centre (y)
WRIST_CY = 0.0495                              # wrist centre (y) from hand mesh
SLEEVE_X = [0.19, 0.284, 0.322, 0.392, 0.474, 0.529]
SLEEVE_U = [1.00, 0.93,  0.90,  0.86,  0.82,  0.80]          # uniform thinning
# cuff stations: x, wrist half-axes (ey, ez) used for the hug target
CUFF_X   = [0.529, 0.568, 0.583, 0.627, 0.641]
CUFF_EY  = [0.039, 0.0375, 0.0365, 0.0365, 0.0385]   # wrist half-width (hand mesh @ x=.64: .038)
CUFF_EZ  = [0.031, 0.0275, 0.0260, 0.0245, 0.0240]   # wrist half-height
CUFF_A_MARGIN, CUFF_C_MARGIN, CUFF_ENCLOSE = 1.14, 1.20, 1.10
WRIST_CZ = 1.4161                              # hand sags a little at the cuff end
CUFF_BLEND = (0.529, 0.568)
HAND_GAP = 0.005                               # min clearance to real hand mesh
HAND_X_MIN = 0.612                             # hand mesh starts at x ~ 0.62


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def cuff_targets():
    """Absolute ring half-extents (a=corner width, b=corner height, c=apex) per station."""
    a_t, b_t, c_t = [], [], []
    for ey, ez in zip(CUFF_EY, CUFF_EZ):
        a = ey * CUFF_A_MARGIN
        c = ez * CUFF_C_MARGIN + 0.002
        Ey, Ez = ey * CUFF_ENCLOSE, ez * CUFF_ENCLOSE
        ys = np.linspace(1e-4, min(a, Ey), 200)
        ze = Ez * np.sqrt(np.clip(1 - (ys / Ey) ** 2, 0, 1))
        b = max(0.0, float(np.max(c + (ze - c) * (a / ys))))   # edge (a,b)->(0,c) clears ellipse
        b = max(b, 0.55 * c)
        a_t.append(a); b_t.append(min(b, c)); c_t.append(c)
    return np.array(a_t), np.array(b_t), np.array(c_t)


A_T, B_T, C_T = cuff_targets()


# ----------------------------------------------------------------------------
# the warp.  aux = per-vertex data fixed from the ORIGINAL mesh (arm weight, role)
# ----------------------------------------------------------------------------
def warp(P, aux, hand_bvh=None, hip_env=None):
    P = np.asarray(P, float)
    x, y, z = P[:, 0].copy(), P[:, 1].copy(), P[:, 2].copy()
    ax, sgn = np.abs(x), np.sign(x)

    # ---- 1. torso -------------------------------------------------------
    mx = 1.0 - smoothstep(TORSO_X_MASK[0], TORSO_X_MASK[1], ax)
    sx = 1.0 - (1.0 - np.interp(z, TORSO_Z, TORSO_SX)) * mx
    sy = 1.0 - (1.0 - np.interp(z, TORSO_Z, TORSO_SY)) * mx
    x1 = x * sx
    y1 = YC + (y - YC) * sy

    # ---- 3. waistband: pull loops onto the hip outline ------------------
    if hip_env is not None:
        wb = 1.0 - smoothstep(BAND_BLEND[0], BAND_BLEND[1], z)
        dx, dy = x1, y1 - HIP_CY
        r = np.maximum(np.hypot(dx, dy), 1e-9)
        th = np.arctan2(dy, dx)
        floor = np.interp(th, hip_env[0], hip_env[1], period=2 * np.pi) + HIP_GAP
        k = np.maximum(1.0, floor / r)
        x1 = x1 + wb * (dx * k - dx)
        y1 = y1 + wb * (dy * k - dy)

    # ---- 2. sleeves + cuffs ---------------------------------------------
    m = aux["arm"]                                   # 0..1 arm skin weight
    xs = np.interp(ax, SLEEVE_X, SLEEVE_U)           # uniform thinning (clamped past 0.529)
    xs = np.where(ax < SLEEVE_X[0], 1.0, xs)
    tw = np.clip((ax - 0.529) / (0.641 - 0.529), 0, 1)
    yp = RING_CY + (WRIST_CY - RING_CY) * tw
    zp = ARM_Z + (WRIST_CZ - ARM_Z) * tw
    # sleeve scaled about the arm axis
    ys_ = yp + (y1 - yp) * xs
    zs_ = zp + (z - zp) * xs
    # cuff rings fitted to wrist: per-vertex absolute targets by role
    xc = np.clip(ax, CUFF_X[0], CUFF_X[-1])
    a_t = np.interp(xc, CUFF_X, A_T); b_t = np.interp(xc, CUFF_X, B_T); c_t = np.interp(xc, CUFF_X, C_T)
    corner = aux["corner"]
    e0 = y1 - RING_CY
    e_fit = np.where(corner, np.sign(e0) * np.minimum(np.abs(e0 + (RING_CY - yp)), a_t), 0.0)
    dz0 = z - zp
    z_fit = np.where(corner, np.sign(dz0) * np.minimum(np.abs(dz0), b_t),
                     np.sign(dz0) * np.minimum(np.abs(dz0), c_t))
    yc_fit = yp + e_fit
    zc_fit = zp + z_fit
    wc = smoothstep(CUFF_BLEND[0], CUFF_BLEND[1], ax)
    # cuff fit is built from the ORIGINAL ring (min(orig, target)) so it can only shrink;
    # past the sleeve end it replaces the sleeve thinning rather than stacking on it
    yt = ys_ + wc * (yc_fit - ys_)
    zt = zs_ + wc * (zc_fit - zs_)
    y1 = y1 + m * (yt - y1)
    z1 = z + m * (zt - z)

    # ---- hand clearance (real hand mesh) --------------------------------
    if hand_bvh is not None:
        idx = np.where((ax >= HAND_X_MIN) & (m > 0.5))[0]
        for i in idx:
            o = Vector((x[i], yp[i], zp[i]))
            v = Vector((0.0, y1[i] - yp[i], z1[i] - zp[i]))
            r = v.length
            if r < 1e-6:
                continue
            d = v / r
            hit = hand_bvh.ray_cast(o, d)
            if hit[0] is not None and hit[3] < 0.12:
                need = hit[3] + HAND_GAP
                if r < need:
                    y1[i] = yp[i] + d.y * need
                    z1[i] = zp[i] + d.z * need
    return np.stack([x1, y1, z1], 1)



def hip_outline(W):
    """polar radius (about hip centre) of the CONVEX hull of the trouser hip zone.
    The trouser top is cut jaggedly, so a convex hull is a robust, slightly conservative floor."""
    sel = (W[:, 2] > HIP_Z[0]) & (W[:, 2] < HIP_Z[1]) & (np.abs(W[:, 0]) < 0.4)
    pts = np.unique(np.round(W[sel][:, :2], 5), axis=0)
    pts = pts[np.lexsort((pts[:, 1], pts[:, 0]))]
    def half(P):
        h = []
        for p in P:
            while len(h) >= 2 and np.cross(h[-1] - h[-2], p - h[-2]) <= 0:
                h.pop()
            h.append(p)
        return h
    hull = np.array(half(pts)[:-1] + half(pts[::-1])[:-1])
    th = np.linspace(-np.pi, np.pi, 361)
    R = np.zeros_like(th)
    c = np.array([0.0, HIP_CY])
    for i, t in enumerate(th):
        d = np.array([np.cos(t), np.sin(t)]); best = 0.0
        for a, b in zip(hull, np.roll(hull, -1, axis=0)):
            e = b - a; den = d[0] * e[1] - d[1] * e[0]
            if abs(den) < 1e-12:
                continue
            ca = a - c
            tt = (ca[0] * e[1] - ca[1] * e[0]) / den
            uu = (ca[0] * d[1] - ca[1] * d[0]) / den
            if tt > 0 and -1e-9 <= uu <= 1 + 1e-9:
                best = max(best, tt)
        R[i] = best
    return th, R


def jacobian_normals(P, N, aux, eps=1e-4):
    """carry custom normals through the (smooth part of the) warp: n' = J^-T n"""
    cols = []
    for ax_ in range(3):
        d = np.zeros(3); d[ax_] = eps
        cols.append((warp(P + d, aux) - warp(P - d, aux)) / (2 * eps))
    J = np.stack(cols, 2)                          # (N,3,3): dF_i/dp_j
    # regularised inverse (band clamp projects loops onto an outline -> near-singular J)
    U, S, Vt = np.linalg.svd(J)
    S = np.maximum(S, 0.15 * S[:, :1])
    Jinv = np.einsum('nij,nj,njk->nik', np.transpose(Vt, (0, 2, 1)), 1.0 / S, np.transpose(U, (0, 2, 1)))
    Jit = np.transpose(Jinv, (0, 2, 1))
    out = np.einsum('nij,nj->ni', Jit, N)
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)


# ----------------------------------------------------------------------------
def world_coords(ob):
    mw = np.array(ob.matrix_world)
    co = np.empty(len(ob.data.vertices) * 3); ob.data.vertices.foreach_get('co', co)
    co = co.reshape(-1, 3)
    return co @ mw[:3, :3].T + mw[:3, 3], mw


def set_world_coords(ob, W):
    mw = np.array(ob.matrix_world)
    local = (W - mw[:3, 3]) @ np.linalg.inv(mw[:3, :3]).T
    ob.data.vertices.foreach_set('co', local.ravel()); ob.data.update()


def front_profile(bvh, zs):
    ys = []
    for z in zs:
        h = bvh.ray_cast(Vector((0.0, -0.4, z)), Vector((0, 1, 0)))
        ys.append(h[0].y if h[0] is not None else np.nan)
    ys = np.array(ys)
    ok = ~np.isnan(ys)
    return np.interp(zs, zs[ok], ys[ok])


def mesh_bvh(ob, W=None):
    me = ob.data; me.calc_loop_triangles()
    if W is None:
        W, _ = world_coords(ob)
    tris = [t.vertices[:] for t in me.loop_triangles]
    return BVHTree.FromPolygons([Vector(v) for v in W], tris)


def main(argv):
    opts = {}
    it = iter(argv)
    for a in it:
        if a.startswith("--"):
            opts[a[2:]] = next(it)
    if "blend" in opts:
        bpy.ops.wm.open_mainfile(filepath=opts["blend"])
    hood, body = bpy.data.objects[HOODIE], bpy.data.objects[BODY]
    me = hood.data

    P0, _ = world_coords(hood)
    # per-vertex aux (from ORIGINAL positions / weights): arm weight + ring role
    names = [g.name for g in hood.vertex_groups]
    arm_idx = [i for i, n in enumerate(names) if n.startswith(("upperarm", "lowerarm", "hand"))]
    arm = np.zeros(len(P0))
    for i, v in enumerate(me.vertices):
        arm[i] = sum(g.weight for g in v.groups if g.group in arm_idx)
    arm = np.clip(arm, 0, 1)
    corner = np.abs(P0[:, 1] - RING_CY) > 0.02
    aux = {"arm": arm, "corner": corner}

    # --- original custom normals (loop order) ------------------------------
    nl = len(me.loops)
    N0 = np.array([c.vector[:] for c in me.corner_normals])
    loop_v = np.empty(nl, int); me.loops.foreach_get('vertex_index', loop_v)

    # --- original front profile of hoodie (for the zippers) ----------------
    zs = np.linspace(0.86, 1.46, 241)
    hood_bvh0 = mesh_bvh(hood, P0)
    yf0 = front_profile(hood_bvh0, zs)

    # --- hand BVH (rest world) ---------------------------------------------
    Wb, _ = world_coords(body)
    hand_bvh = mesh_bvh(body, Wb)

    # --- warp the hoodie -----------------------------------------------------
    hip_env = hip_outline(Wb)
    P1 = warp(P0, aux, hand_bvh, hip_env)
    set_world_coords(hood, P1)
    N1 = jacobian_normals(P0[loop_v], N0, {k: v[loop_v] for k, v in aux.items()})  # smooth part only
    me.normals_split_custom_set(N1.tolist())
    me.update()

    # --- zippers follow the new front surface ------------------------------
    hood_bvh1 = mesh_bvh(hood, P1)
    dy = front_profile(hood_bvh1, zs) - yf0
    for n in ZIPPERS:
        ob = bpy.data.objects[n]
        W, _ = world_coords(ob)
        W[:, 1] += np.interp(W[:, 2], zs, dy)
        set_world_coords(ob, W)

    d = np.linalg.norm(P1 - P0, axis=1)
    print("hoodie verts moved: %d / %d  (max %.1f cm, mean %.2f cm)" % ((d > 1e-6).sum(), len(d), d.max() * 100, d.mean() * 100))
    print("cuff targets a/b/c:", np.round(A_T, 4), np.round(B_T, 4), np.round(C_T, 4))

    if "out" in opts:
        bpy.ops.wm.save_as_mainfile(filepath=opts["out"], compress=True)
        print("saved", opts["out"])
    if "glb" in opts:
        export_glb(opts["glb"])


def export_glb(path):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    keep = [ARMATURE, HOODIE] + ZIPPERS
    for n in keep:
        bpy.data.objects[n].select_set(True)
    bpy.context.view_layer.objects.active = bpy.data.objects[ARMATURE]
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
                              export_apply=False, export_skins=True, export_animations=False,
                              export_yup=True, export_normals=True, export_texcoords=True)
    print("exported", path)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    main(args)
