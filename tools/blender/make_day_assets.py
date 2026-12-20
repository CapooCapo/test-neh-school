# Ngày 2 props: blender -b --factory-startup -P tools/blender/make_day_assets.py -- assets/day
# Builds the school day's small props and exports them as glTF binaries.
# blender -b -P make_assets.py -- <out_dir>
import bpy, bmesh, sys, math, random

out = sys.argv[sys.argv.index("--") + 1]

def reset():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for block in (bpy.data.meshes, bpy.data.materials):
        for item in list(block):
            block.remove(item)

def material(name, rgb, rough=0.6, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*rgb, 1)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    return m

def cube(name, size, loc, mat, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0:
        mod = o.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
    o.data.materials.append(mat)
    return o

def export(path):
    bpy.ops.object.select_all(action="SELECT")
    for o in bpy.context.selected_objects:
        if o.type == "MESH":
            bpy.context.view_layer.objects.active = o
            for mod in o.modifiers:
                bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=False, export_apply=True)

# --- Food tray: a stainless canteen tray with five pressed compartments, rice, ribs, greens, soup.
reset()
steel = material("Steel", (0.72, 0.74, 0.76), 0.28, 0.85)
rice = material("Rice", (0.95, 0.94, 0.88), 0.9)
rib = material("Rib", (0.55, 0.27, 0.12), 0.55)
green = material("Greens", (0.22, 0.52, 0.18), 0.7)
soup = material("Soup", (0.85, 0.62, 0.25), 0.15)
egg = material("Egg", (0.98, 0.82, 0.25), 0.5)
W, D = 0.36, 0.27
cube("TrayBase", (W, D, 0.012), (0, 0, 0.006), steel, 0.004)
for side in (-1, 1):
    cube("RimX", (W, 0.01, 0.03), (0, side * (D / 2 - 0.005), 0.02), steel, 0.003)
    cube("RimY", (0.01, D, 0.03), (side * (W / 2 - 0.005), 0, 0.02), steel, 0.003)
# Dividers: one across, two short ones on the front row.
cube("DivMain", (W - 0.02, 0.006, 0.022), (0, 0.025, 0.017), steel)
for x in (-0.06, 0.06):
    cube("DivFront", (0.006, 0.1, 0.022), (x, 0.075, 0.017), steel)
cube("DivBack", (0.006, D / 2 + 0.01, 0.022), (0.02, -0.06, 0.017), steel)
# Rice mound (back left), ribs (back right), three front cells.
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.07, location=(-0.07, -0.055, 0.012), segments=20, ring_count=10)
o = bpy.context.object; o.scale = (1.15, 0.85, 0.42); o.data.materials.append(rice); o.name = "Rice"
for i in range(3):
    cube("Rib%d" % i, (0.085, 0.028, 0.018), (0.1, -0.1 + i * 0.035, 0.022), rib, 0.006)
    bpy.context.object.rotation_euler[2] = 0.15 * (i - 1)
random.seed(4)
for i in range(9):
    bpy.ops.mesh.primitive_ico_sphere_add(radius=0.012, location=(-0.12 + random.uniform(-0.03, 0.03), 0.075 + random.uniform(-0.03, 0.03), 0.018), subdivisions=1)
    o = bpy.context.object; o.scale = (1.4, 1, 0.5); o.data.materials.append(green); o.name = "Leaf%d" % i
bpy.ops.mesh.primitive_cylinder_add(radius=0.04, depth=0.006, location=(0.0, 0.075, 0.022), vertices=24)
o = bpy.context.object; o.data.materials.append(soup); o.name = "Soup"
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.03, location=(0.12, 0.075, 0.016), segments=16, ring_count=8)
o = bpy.context.object; o.scale = (1.2, 1, 0.35); o.data.materials.append(egg); o.name = "Egg"
export(out + "/food_tray.glb")

# --- Comic books: a stack of thin books with bright covers.
reset()
pages = material("Pages", (0.93, 0.91, 0.84), 0.9)
covers = [material("Cover%d" % i, c, 0.5) for i, c in enumerate([(0.85, 0.2, 0.18), (0.15, 0.45, 0.85), (0.95, 0.75, 0.15), (0.2, 0.65, 0.35), (0.55, 0.25, 0.7)])]
z = 0.0
random.seed(7)
for i in range(5):
    t = 0.012
    yaw = random.uniform(-0.25, 0.25)
    page = cube("Pages%d" % i, (0.17, 0.25, t), (0.004, 0, z + t / 2), pages)
    cover_top = cube("CoverTop%d" % i, (0.176, 0.256, 0.0016), (0, 0, z + t + 0.0008), covers[i])
    cover_bot = cube("CoverBot%d" % i, (0.176, 0.256, 0.0016), (0, 0, z + 0.0008), covers[i])
    spine = cube("Spine%d" % i, (0.004, 0.256, t + 0.003), (-0.087, 0, z + t / 2), covers[i])
    for o in (page, cover_top, cover_bot, spine):
        o.rotation_euler[2] = yaw
    z += t + 0.003
export(out + "/comic_stack.glb")
print("done")
