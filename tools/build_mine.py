"""Build Twin Bore's mesh library in Blender 5.2. Run in an empty scene
with Blender's Python API or via Blender MCP. Only the MineKit collection
is replaced. Coordinates below are in tiles, +Y up and +Z toward the camera.
"""

import itertools
from math import cos, pi, sin, tau
from pathlib import Path
from random import Random

import bpy
from mathutils import Euler, Vector

output = Path(__file__).resolve().parents[1] / "assets" / "mine.glb"
rng = Random(1937)
rand = rng.uniform
kit = bpy.data.collections.get("MineKit")
if kit:
    for obj in list(kit.objects):
        mesh = obj.data
        bpy.data.objects.remove(obj, do_unlink=True)
        if not mesh.users:
            bpy.data.meshes.remove(mesh)
else:
    kit = bpy.data.collections.new("MineKit")
    bpy.context.scene.collection.children.link(kit)
verts, faces, colors = [], [], []


def tone(c, factor):
    return "".join(f"{min(255, int(int(c[i : i + 2], 16) * factor)):02x}" for i in (0, 2, 4))


def face(points, color):
    start = len(verts)
    verts.extend((x, -z, y) for x, y, z in points)
    faces.append(tuple(range(start, len(verts))))
    colors.append(color)


def rings(p, loops, c, rot=(0, 0, 0), scatter=0):
    matrix = Euler(rot).to_matrix()
    loops = [[Vector(p) + matrix @ Vector(v) for v in loop] for loop in loops]
    face(loops[0][::-1], c)
    for a, b in itertools.pairwise(loops):
        for j in range(len(a)):
            col = tone(c, rand(1 - scatter, 1 + scatter)) if scatter else c
            face([a[j - 1], a[j], b[j], b[j - 1]], col)
    face(loops[-1], c)


def box(x, y, z, w, h, d, c, bevel=0, angle=0):
    a, b, f = w / 2, h / 2, d / 2
    r = min(a * 0.9, b * 0.9, f * 0.9, bevel)

    def loop(t, i):
        u, v, s = a - i, b - i, max(0, r - i * 0.65)
        if not r:
            return [(-u, -v, t), (u, -v, t), (u, v, t), (-u, v, t)]
        return [
            (-u + s, -v, t),
            (u - s, -v, t),
            (u, -v + s, t),
            (u, v - s, t),
            (u - s, v, t),
            (-u + s, v, t),
            (-u, v - s, t),
            (-u, -v + s, t),
        ]

    ls = [loop(-f, r), loop(-f + r, 0), loop(f - r, 0), loop(f, r)] if r else [loop(-f, 0), loop(f, 0)]
    rings((x, y, z), ls, c, (0, 0, angle))


def lathe(p, profile, c, n=10, rot=(0, 0, 0), scatter=0):
    rings(
        p,
        [
            [(r * cos(tau * i / n + phase), r * sin(tau * i / n + phase), z) for i in range(n)]
            for z, r, phase in profile
        ],
        c,
        rot,
        scatter,
    )


def disk(x, y, z, r, d, c, n=12, rot=(0, 0, 0)):
    lathe((x, y, z), [(-d / 2, r, 0), (d / 2, r, 0)], c, n, rot)


def gem(x, y, z, r, h, c, a=0):
    lathe(
        (x, y, z),
        [(-h * 0.5, r * 0.7, 0), (h * 0.21, r, 0.05), (h * 0.5, r * 0.2, 0.32)],
        c,
        6,
        (-1.03, 0, a),
        0.24,
    )


def finish(name):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    attr = mesh.color_attributes.new(name="Paint", type="BYTE_COLOR", domain="CORNER")
    uv = mesh.uv_layers.new(name="Light")
    for poly, c in zip(mesh.polygons, colors):
        rgba = [int(c[i : i + 2], 16) / 255 for i in (0, 2, 4)] + [1.0]
        for i in poly.loop_indices:
            if name == "Horizon" and mesh.vertices[mesh.loops[i].vertex_index].co.z > 0:
                rgba = [0.24, 0.54, 0.77, 1.0]
            attr.data[i].color_srgb = rgba
            uv.data[i].uv = (2.0 if name == "Horizon" else (1.0 if c.endswith("*") else 0.0), 0.0)
    obj = bpy.data.objects.new(name, mesh)
    kit.objects.link(obj)
    # Space out parts for inspection in Blender. Godot uses the local meshes.
    k = len(kit.objects) - 1
    obj.location = (k % 10 * 3, k // 10 * 4, 0)
    verts.clear()
    faces.clear()
    colors.clear()


ink, steel, dark, frost = "152035", "8499b1", "33415c", "e6f4ff"
amber, ice, hot = "ffb53a*", "83faff*", "ff5844*"
vertical = (-pi / 2, 0, 0)
along = (0, pi / 2, 0)

# Split, chipped strata. The solid back of each piece seals its neighbours.
for i in range(12):
    box(0, 0, -0.57, 1, 1, 1.05, "705866")
    pts = [
        (-0.5, -0.5),
        (rand(-0.3, 0.3), -0.5),
        (0.5, -0.5),
        (0.5, rand(-0.3, 0.3)),
        (0.5, 0.5),
        (rand(-0.3, 0.3), 0.5),
        (-0.5, 0.5),
        (-0.5, rand(-0.3, 0.3)),
    ]
    middle = (rand(-0.23, 0.23), rand(-0.23, 0.23), rand(0.12, 0.2))
    edge = [(x * rand(0.88, 0.99), y * rand(0.88, 0.99), rand(0.05, 0.13)) for x, y in pts]
    for j in range(8):
        x, y = pts[j - 1]
        u, v = pts[j]
        face([(x, y, -0.06), (u, v, -0.06), edge[j], edge[j - 1]], tone("cebdc6", rand(0.8, 1.1)))
        face([edge[j - 1], edge[j], middle], tone("fff9f1", rand(0.81, 1)))
    for j in range(rng.randint(0, 4)):
        x, y = rand(-0.37, 0.37), rand(-0.37, 0.37)
        box(
            x,
            y,
            0.145,
            rand(0.055, 0.22),
            rand(0.025, 0.085),
            0.052,
            rng.choice(["af9390", "ffe7bd", "d8b9a8"]),
            0.018,
            rand(-0.5, 0.5),
        )
    finish("Rock" + str(i))

for label, c in [("Turf", "71a644"), ("Moss", "44e2b7")]:
    box(0, 0.428, -0.46, 1, 0.145, 1.26, c, 0.034)
    for j in range(8):
        box(
            -0.44 + j * 0.126,
            0.398,
            0.159,
            0.14,
            rand(0.12, 0.31),
            0.08,
            tone(c, rand(0.77, 1.16)),
            0.027,
        )
    for j in range(13):
        box(
            rand(-0.45, 0.45),
            0.52,
            rand(-0.9, 0.07),
            0.05,
            rand(0.07, 0.24),
            0.05,
            tone(c, rand(0.88, 1.29)),
            0,
            rand(-0.68, 0.68),
        )
    finish(label)
for k in range(3):
    for x, y, r, h, a in [
        (-0.21, -0.08, 0.119, 0.43, 0.6),
        (0.03, 0.02, 0.17, 0.63, -0.18),
        (0.23, -0.13, 0.105, 0.38, -0.78),
    ]:
        gem(x, y, 0.205, r, h, "fcfbff", a + 0.28 * k - 0.26)
        box(x - 0.038, y + 0.07, 0.205 + r, 0.045, 0.111, 0.035, "fffbe7*", 0.009, a + 0.28 * k - 0.26)
    finish("Vein" + str(k))
lathe(
    (0, 0, 0),
    [(-0.48, 0.12, 0), (-0.29, 0.37, 0.22), (0.07, 0.482, 0), (0.32, 0.373, 0.4), (0.465, 0.16, 0.17)],
    "847e87",
    9,
    (0.33, -0.17, 0.3),
    0.27,
)
finish("Boulder")
for i in range(8):
    x, y, r = rand(-0.32, 0.32), rand(-0.3, 0.26), rand(0.07, 0.18)
    disk(x, y, 0.21, r, 0.091, "49804a", 8)
    disk(x, y, 0.26, r * 0.75, 0.033, "bafd6c*", 8)
    disk(x - 0.02, y + 0.035, 0.29, 0.027, 0.01, "fcffcf*")
finish("Gas")
for k in ["Plate", "Switch", "Lift", "Vault", "Core", "Relic"]:
    box(0, 0, -0.455, 1, 1, 1.23, ink, 0.043)
    box(0, 0, 0.154, 0.94, 0.89, 0.105, dark if k != "Plate" else steel, 0.045)
    for x in [-0.38, 0.38]:
        for y in [-0.35, 0.35]:
            disk(x, y, 0.214, 0.046, 0.028, ink, 6)
    if k == "Plate":
        for j in range(4):
            box(-0.345 + j * 0.23, 0.015, 0.218, 0.128, 0.35, 0.03, ink, 0, -0.42)
            box(-0.345 + j * 0.23, 0.015, 0.24, 0.081, 0.35, 0.03, "ffb029", 0, -0.42)
    else:
        c = {"Switch": ice, "Lift": "62ff9a*", "Vault": "4e9dab", "Core": amber, "Relic": "ffdc66*"}[k]
        box(0, 0.454, -0.44, 0.9, 0.09, 1.25, c, 0.03)
        disk(0, 0, 0.237, 0.354, 0.09, ink, 8)
        if k in ["Core", "Relic"]:
            for a in range(8):
                t = tau * a / 8
                box(0.32 * cos(t), 0.32 * sin(t), 0.311, 0.092, 0.168, 0.07, c, 0.02, t)
            gem(0, 0, 0.352, 0.217, 0.65, c)
        else:
            disk(0, 0, 0.291, 0.278, 0.04, c, 6)
            disk(0, 0, 0.317, 0.202, 0.04, ink, 6)
            for s in [-1, 1]:
                box(s * 0.069, 0, 0.348, 0.183, 0.06, 0.03, c, 0, -s * 0.66)
    finish(k)

for k, c in [("Ice", "6bd1ef"), ("Lava", "ed4220"), ("Fault", "9d7962")]:
    box(0, 0, -0.464, 1, 1, 1.22, c, 0.018)
    for j in range(6):
        x = -0.42 + j * 0.167
        box(x, 0, 0.146, 0.16, rand(0.48, 0.94), 0.061, tone(c, rand(0.7, 1.17)), 0.022, 0.17)
    for j in range(3):
        x, y = rand(-0.45, 0.45), 0.5
        for m in range(5):
            u = min(0.45, max(-0.45, x + rand(-0.22, 0.22)))
            a = Vector((u - x, -0.2))
            box(
                (x + u) / 2,
                y - 0.1,
                0.19,
                0.042 if k != "Lava" else 0.079,
                a.length + 0.018,
                0.022,
                {"Ice": "dffaff*", "Lava": "ffb024*", "Fault": "422e37"}[k],
                0,
                a.angle_signed(Vector((0, 1))) * -1,
            )
            x, y = u, y - 0.2
    finish(k)

# Tracked borers. All tiers share pivot points, so parts can be swapped independently.
for player, paint in enumerate(["ff8719", "12daca"]):
    box(-0.046, -0.074, 0, 0.83, 0.35, 0.61, paint, 0.067)
    box(0.034, 0.168, 0, 0.459, 0.415, 0.52, paint, 0.073)
    box(0.072, 0.186, 0, 0.407, 0.244, 0.558, ink, 0.047)
    box(0.091, 0.201, 0, 0.394, 0.183, 0.567, "32728e", 0.03)
    for z in [-0.29, 0.29]:
        box(0.069, 0.23, z, 0.245, 0.034, 0.012, "94efff*", 0, 0.09)
        box(-0.028, 0.19, z, 0.02, 0.21, 0.015, ink, 0, 0.12)
        box(-0.072, -0.091, z * 1.13, 0.52, 0.143, 0.039, ink, 0.023)
        for j in range(5):
            box(-0.249 + 0.076 * j, -0.089, z * 1.21, 0.035, 0.09, 0.012, paint, 0, -0.29)
    box(0.043, 0.375, 0, 0.54, 0.067, 0.622, paint, 0.029)
    box(-0.184, 0.437, -0.142, 0.033, 0.235, 0.03, ink)
    disk(-0.184, 0.566, -0.142, 0.046, 0.063, hot, 8)
    box(-0.391, 0.15, -0.18, 0.064, 0.42, 0.08, dark, 0.014)
    box(-0.391, 0.347, -0.18, 0.099, 0.078, 0.1, ink, 0.013)
    for z in [-0.252, 0.252]:
        box(-0.045, -0.298, z, 0.874, 0.226, 0.219, ink, 0.09)
        for j in range(9):
            box(-0.411 + j * 0.09, -0.394, z, 0.068, 0.031, 0.237, dark, 0.008)
    finish("Cab" + str(player))
disk(0, 0, 0, 0.089, 0.036, steel, 10)
disk(0, 0, 0.02, 0.062, 0.028, dark, 8)
box(0, 0, 0.038, 0.08, 0.026, 0.021, frost)
finish("Wheel")
for lv, c in enumerate(["acbed1", "d59457", "ffd141", "52e7ff", "c98eff", "fff5dc"]):
    box(0, -0.17, 0, 0.77, 0.061, 0.718, c, 0.022)
    for s in [-1, 1]:
        for j in range(lv):
            disk(-0.304 + j * 0.121, -0.163, s * 0.373, 0.024, 0.019, frost, 6)
        if lv > 1:
            box(0.255, 0.206, s * 0.292, 0.05, 0.29, 0.043, c, 0.012, 0.14)
        if lv > 3:
            box(-0.026, -0.213, s * 0.376, 0.83, 0.062, 0.04, c, 0.014)
        if lv == 5:
            box(0.024, 0.342, s * 0.315, 0.49, 0.027, 0.018, ice)
    finish("Hull" + str(lv))
    h = 0.29 + lv * 0.041
    disk(-0.326, 0.046 + h * 0.5, 0.181, 0.111, h, c, 10, vertical)
    for j in range(1 + int(lv >= 2)):
        disk(-0.326, 0.141 + j * 0.175, 0.181, 0.124, 0.047, ink, 10, vertical)
    if lv >= 3:
        box(-0.325, 0.239, 0.297, 0.031, 0.224, 0.025, ice)
    if lv >= 4:
        disk(-0.405, 0.177, 0.034, 0.071, 0.313, c, 8, vertical)
    finish("Tank" + str(lv))
    box(-0.322, 0.061, 0, 0.303, 0.081, 0.696, dark, 0.022)
    for s in [-1, 1]:
        box(-0.331, 0.077 + lv * 0.012, s * 0.33, 0.287, 0.078 + lv * 0.03, 0.047, c, 0.013)
    finish("Cargo" + str(lv))
    for i in range(1 + lv // 2):
        box(0.261, 0.335 + i * 0.055, 0, 0.126, 0.072, 0.35 + 0.05 * lv, ink, 0.023)
        box(0.327, 0.335 + i * 0.055, 0, 0.035, 0.052, 0.28 + 0.05 * lv, "fff7bb*", 0.012)
    box(0.218, 0.331, 0.309, 0.125, 0.093, 0.061, c, 0.021)
    box(0.223, 0.333, 0.345, 0.087, 0.056, 0.018, "fffacb*")
    finish("Lamp" + str(lv))
    for x in [-0.286, 0.206]:
        lathe(
            (x, -0.342, 0),
            [(-0.126, 0.077 + lv * 0.012, 0), (-0.046, 0.067, 0), (0.05, 0.094, 0)],
            c,
            8,
            vertical,
        )
    finish("Thruster" + str(lv))
    disk(0.001, 0, 0, 0.164, 0.149, ink, 12, along)
    for j in range(4 + lv):
        t = j / (4 + lv)
        length = 0.385 + lv * 0.023
        r = (1 - t) * (0.161 + lv * 0.006)
        lathe(
            (0.055 + t * length, 0, 0),
            [(0, r * 0.75, 0), (0.032, r, 0.18), (0.041 + length / (lv + 4), r * 0.45, 0.32)],
            c if j % 2 == 0 else steel,
            8,
            along,
            0.15,
        )
        if lv >= 2 and j < 4:
            box(0.089 + t * length, r * 0.88, 0, 0.054, 0.059, 0.054, ink)
    if lv > 3:
        disk(0.455 + lv * 0.023, 0, 0, 0.04, 0.09, ice, 6, along)
    finish("Bit" + str(lv))
for c in [amber, "ffe64a*", ice]:
    for x in [-0.286, 0.206]:
        lathe((x, 0, 0), [(-0.49, 0.003, 0), (-0.132, 0.103, 0.12), (0, 0.08, 0)], c, 7, vertical)
    finish("Jet" + c[:4])
for s in [-1, 1]:
    box(-0.04, 0.01, s * 0.38, 0.842, 0.043, 0.023, amber)
finish("Shield")

# Corrugated surface refinery, hazard stripes, canopy and illuminated sign.
box(0, 1.1, 0, 4.58, 2.2, 1.95, "514158", 0.094)
for j in range(26):
    box(-2.17 + j * 0.174, 1.12, 0.99, 0.093, 2.15, 0.062, "79596a")
for x in [-2.21, 0.48, 2.21]:
    box(x, 1.09, 1.04, 0.157, 2.18, 0.179, dark, 0.036)
box(-0.87, 0.95, 1.054, 2.34, 1.9, 0.17, ink, 0.063)
for j in range(9):
    box(-0.87, 0.113 + j * 0.189, 1.165, 2.17, 0.17, 0.072, dark, 0.012)
for j in range(4):
    box(0.827 + j * 0.36, 1.388, 1.117, 0.301, 0.65, 0.16, "ffe197*", 0.043)
box(0, 2.219, 0, 4.94, 0.27, 2.52, "bf4c31", 0.083)
box(0, 2.098, 1.27, 4.76, 0.05, 0.053, amber)
for x in [-1.19, 1.19]:
    box(x, 2.612, 0.55, 0.114, 0.724, 0.117, ink)
box(0, 2.965, 0.602, 3.475, 0.948, 0.194, "f59836", 0.057)
box(0, 2.965, 0.711, 3.354, 0.845, 0.055, ink, 0.022)
for j, letter in enumerate(
    ["110101101101110", "111100110100111", "111101111100100", "111101101101111", "111010010010010"]
):
    for i, v in enumerate(letter):
        if v == "1":
            box(
                (j - 2) * 0.624 + (i % 3 - 1) * 0.14,
                2.965 + (2 - i // 3) * 0.134,
                0.755,
                0.146,
                0.139,
                0.044,
                "ffdc71*",
            )
for x in [-2.01, 1.87]:
    disk(x, 2.933, -0.54, 0.176, 1.56, dark, 10, vertical)
    for y in [3.22, 3.55]:
        disk(x, y, -0.54, 0.184, 0.132, "e4653d", 10, vertical)
box(1.49, 0.488, 1.339, 0.495, 0.963, 0.346, "e14634", 0.075)
box(1.49, 0.701, 1.527, 0.345, 0.253, 0.054, ice, 0.013)
box(1.49, 0.277, 1.527, 0.345, 0.203, 0.054, ink)
finish("Depot")

for k in ["Gate", "LiveGate"]:
    c = "bd7aff*" if k == "LiveGate" else "65547b"
    for s in [-1, 1]:
        box(2.45 * s, 1.62, 0, 0.618, 3.39, 0.911, dark, 0.097)
        box(2.45 * s, 0.377, 0, 0.959, 0.835, 1.065, ink, 0.106)
        for j in range(5):
            box(2.45 * s, 0.998 + 0.52 * j, 0.458, 0.122, 0.326, 0.089, c, 0.031)
    for i in range(15):
        t = pi * (i + 0.5) / 15
        box(2.45 * cos(t), 3.285 + 2.45 * sin(t), 0, 0.734, 0.52, 0.92, dark, 0.073, t)
        box(2.45 * cos(t), 3.285 + 2.45 * sin(t), 0.47, 0.331, 0.11, 0.058, c, 0.013, t)
    disk(0, 5.72, 0.51, 0.423, 0.204, ink, 8)
    disk(0, 5.72, 0.626, 0.304, 0.155, amber if k == "LiveGate" else c, 8)
    finish(k)
for i in range(28):
    t = i * tau / 28
    if i % 7 != 0:
        box(cos(t), sin(t), 0, 0.074, 0.226, 0.08, "e7baff*", 0.022, t)
finish("Portal")

# Guardian with independent flywheel, concentric iris and shield vanes.
lathe(
    (0, 0, 0),
    [(-0.92, 0.66, 0), (-0.3, 1.1, 0), (0.35, 1.08, 0), (0.67, 0.774, 0)],
    dark,
    12,
    scatter=0.16,
)
for i in range(8):
    a = tau * i / 8
    box(0.89 * cos(a), 0.89 * sin(a), 0.378, 0.509, 0.58, 0.612, steel, 0.102, a)
    box(1.09 * cos(a), 1.09 * sin(a), 0.661, 0.2, 0.392, 0.191, ink, 0.046, a)
    disk(0.86 * cos(a), 0.86 * sin(a), 0.705, 0.069, 0.031, ink, 6)
disk(0, 0, 0.662, 0.77, 0.198, ink, 16)
disk(0, 0, 0.775, 0.643, 0.086, steel, 16)
disk(0, 0, 0.818, 0.571, 0.102, ink, 16)
finish("Warden")
disk(0, 0, 0.922, 0.451, 0.139, "ffffff*", 16)
disk(0, 0, 1.014, 0.239, 0.084, ink, 10)
disk(-0.121, 0.138, 1.068, 0.093, 0.028, "ffffff*", 8)
for i in range(8):
    t = tau * i / 8
    box(1.078 * cos(t), 1.078 * sin(t), 0.778, 0.065, 0.236, 0.058, "ffffff*", 0.018, t)
finish("Iris")
for i in range(3):
    for j in range(8):
        t = i * tau / 3 + j * 0.201
        box(1.508 * cos(t), 1.508 * sin(t), 0, 0.112, 0.304, 0.201, "ffffff*", 0.038, t)
finish("Vanes")

# Layered mesas, conifers, wind farm and crystal grotto.
for i in range(3):
    lathe(
        (0, 0, 0),
        [
            (-0.45, 0.75, 0),
            (0.04, 0.54, 0.08),
            (0.61, 0.41, 0.22),
            (0.89, 0.31, 0.18),
            (0.99, 0.22, 0.15),
        ],
        "ffffff",
        8 + i,
        vertical,
        0.115,
    )
    finish("Mesa" + str(i))
disk(0, 0.428, 0, 0.067, 0.91, "553f4c", 7, vertical)
for j in range(3):
    lathe(
        (0, 0.53 + 0.291 * j, 0),
        [(-0.21, 0.452 - 0.067 * j, 0), (-0.14, 0.431 - 0.064 * j, 0.01), (0.51, 0.024, 0.16)],
        ["184659", "236065", "407f72"][j],
        7,
        vertical,
        0.149,
    )
finish("Pine")
for j in range(5):
    gem(
        rand(-0.85, 0.85),
        0.83,
        rand(-0.46, 0.46),
        rand(0.198, 0.517),
        rand(1.75, 3.62),
        "449cc4",
        rand(-0.5, 0.5),
    )
finish("Spire")
lathe((0, 0, 0), [(0, 0.103, 0), (3.44, 0.059, 0)], "e2c3ac", 9, vertical)
disk(0, 3.44, 0, 0.14, 0.355, ink)
finish("Tower")
disk(0, 0, 0.02, 0.146, 0.156, "db7951")
for j in range(3):
    t = j * tau / 3
    box(0.88 * cos(t), 0.88 * sin(t), 0, 1.641, 0.122, 0.084, "fff2d4", 0.04, t)
    box(1.485 * cos(t), 1.485 * sin(t), 0.04, 0.128, 0.128, 0.084, "e6693a", 0.023, t)
finish("Rotor")
for j in range(6):
    box(
        rand(-1.6, 1.6),
        rand(-0.2, 0.2),
        rand(-0.32, 0.32),
        rand(1, 2.5),
        rand(0.183, 0.541),
        1,
        "ffe4bf*",
        0.083,
    )
finish("Cloud")
disk(0, 0, 0, 1, 0.111, "ffe9a9*", 48)
finish("Sun")
for j in range(28):
    x = j * 0.5 - 6.75
    box(x, -5.1, 0, 0.53, 10 + rand(0.02, 0.22), 0.18, rng.choice(["f74711*", "eb410b*", "ed4908*"]))
    box(x, -0.031, 0.096, 0.54, rand(0.09, 0.24), 0.141, "ffcf48*", 0.041)
finish("Flood")
box(0, -0.5, 0, 1, 1, 0.11, "bb2811*")
finish("Pool")
# Sky and distant ridges. No textures: tune the four vertex colours for dusk.
face([(-140, -14, 0), (140, -14, 0), (140, 29, 0), (-140, 29, 0)], "ffdb9e")
finish("Horizon")
for k in range(3):
    lathe(
        (0, 0, 0),
        [(-0.61, 0.97, 0), (0, 0.72, 0.16), (0.58, 0.355, 0.42), (0.96, 0.035, 0.12)],
        "eee7f1",
        7 + k,
        vertical,
        0.13,
    )
    finish("Peak" + str(k))
# Flood front and boiler ribs in the Warden's hall.
box(0, -0.5, 0, 1, 1, 0.22, "222639", 0.035)
for i in range(4):
    box(0, -0.17 - 0.22 * i, 0.131, 0.93, 0.077, 0.099, "384057", 0.012)
finish("Grille")
box(0, 0, 0, 1, 1, 0.114, "140f23")
finish("Backing")
box(0, 0, -0.365, 0.50, 0.50, 1.04, "fff1ec", 0.066)
finish("Chip")
for j in range(8):
    disk(
        0,
        0,
        -0.18 + j * 0.035,
        2.22 - j * 0.28,
        0.043,
        ["322250", "573587", "482785", "753e9c", "5e2ebb", "8946bf", "a563cd", "d1a5ff*"][j],
        32,
    )
finish("Vortex")
box(0, 0, 0, 0.869, 10.92, 0.572, ink, 0.09)
for s in [-1, 1]:
    box(s * 0.31, 0, 0.306, 0.101, 10.55, 0.067, steel, 0.025)
    box(s * 0.156, 0, 0.322, 0.055, 9.9, 0.066, ice)
for i in range(5):
    box(0, -4.5 + 2.2 * i, 0.409, 1.08, 0.327, 0.362, dark, 0.067)
    box(0, -4.5 + 2.2 * i, 0.604, 0.62, 0.067, 0.027, "3df7dc*")
finish("Pillar")
# Export a single named library. The UV channel records which paint emits light.
bpy.ops.object.select_all(action="DESELECT")
for obj in kit.objects:
    obj.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=str(output),
    use_selection=True,
    export_materials="NONE",
    export_vertex_color="ACTIVE",
    export_normals=True,
    export_texcoords=True,
    export_yup=True,
)
print(output, output.stat().st_size)
