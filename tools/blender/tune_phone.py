# Tune Night 0's phone grip by hand, seen from the player's eye.
#
# Usage (from the project root, Blender with its window):
#   blender assets/psx-first-person-arms-free-game-assets/arms_rig.orig.blend \
#       --python tools/blender/tune_phone.py
#
# Builds every hold pose (make_hold_poses.py), then leaves the arms on hold_phone with a
# phone-sized "Phone" riding on the right hand and the camera at the game's eye (Numpad 0).
# Turn the finger bones, drag handIK.R to move the whole hand, move/turn Phone. Then
# sidebar (N) > NEH > "Lưu vào game": writes tools/blender/hold_phone.json and re-exports
# arms_rig.glb; Godot picks it up when its window gets focus.
import importlib.util
import json
import math
import os

import bpy
from mathutils import Matrix

_spec = importlib.util.spec_from_file_location(
    "make_hold_poses", os.path.join(os.getcwd(), "tools", "blender", "make_hold_poses.py"))
poses = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(poses)

PHONE = "Phone"
# Same size as held_item.gd's phone_model(): 7.4 x 15.2 x 0.9 cm, screen on +Z.
PHONE_SIZE = (0.074, 0.152, 0.009)
# The game's eye relative to the rig (held_item.gd: arms at -BASE_POSITION + HAND_REACH)
# and its field of view (player.gd).
EYE = (-0.02, 0.12, 1.783)
FOV_DEGREES = 73.0


def material(name, colour, emit=0.0):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.diffuse_color = colour
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = colour
    if emit > 0:
        bsdf.inputs["Emission Color"].default_value = colour
        bsdf.inputs["Emission Strength"].default_value = emit
    return mat


def build_phone(rig, socket):
    old = bpy.data.objects.get(PHONE)
    if old is not None:
        bpy.data.objects.remove(old)
    w, h, d = PHONE_SIZE
    mesh = bpy.data.meshes.new(PHONE)
    x, y, z = w / 2, h / 2, d / 2
    verts = [(sx * x, sy * y, sz * z) for sz in (-1, 1) for sy in (-1, 1) for sx in (-1, 1)]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(material("PhoneCase", (0.09, 0.1, 0.12, 1)))
    mesh.materials.append(material("PhoneScreen", (0.1, 0.18, 0.45, 1), 0.6))
    mesh.polygons[1].material_index = 1  # +Z face: the screen.
    phone = bpy.data.objects.new(PHONE, mesh)
    bpy.context.scene.collection.objects.link(phone)
    phone.parent = rig
    phone.parent_type = "BONE"
    phone.parent_bone = poses.PHONE_BONE
    phone.matrix_world = socket.matrix_world.copy()
    socket.hide_set(True)
    return phone


def eye_camera():
    data = bpy.data.cameras.get("PlayerEye") or bpy.data.cameras.new("PlayerEye")
    data.sensor_fit = "VERTICAL"
    data.angle_y = math.radians(FOV_DEGREES)
    data.clip_start = 0.02
    cam = bpy.data.objects.get("PlayerEye") or bpy.data.objects.new("PlayerEye", data)
    if cam.name not in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.link(cam)
    cam.location = EYE
    cam.rotation_euler = (math.radians(90), 0, math.radians(180))
    scene = bpy.context.scene
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720


def set_up_view(rig):
    rig.animation_data.action = bpy.data.actions["hold_phone"]
    bpy.context.scene.frame_set(1)
    # Only the arms and the phone: the pack's knife, cubes and bone widgets stay out of the way.
    for obj in bpy.data.objects:
        if obj.type == "MESH" and obj.name not in (poses.MESH, PHONE):
            obj.hide_set(True)
    for window in bpy.context.window_manager.windows:
        for area in window.screen.areas:
            if area.type == "VIEW_3D":
                space = area.spaces.active
                space.region_3d.view_perspective = "CAMERA"
                space.shading.type = "SOLID"
                space.shading.color_type = "TEXTURE"
                space.overlay.show_relationship_lines = False
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")


class NEH_OT_save_phone(bpy.types.Operator):
    bl_idname = "neh.save_phone"
    bl_label = "Lưu vào game"
    bl_description = "Ghi tư thế tay và chỗ đặt điện thoại vào hold_phone.json, xuất lại arms_rig.glb"

    def execute(self, context):
        rig = bpy.data.objects[poses.RIG]
        phone = bpy.data.objects[PHONE]
        if context.object is not None and context.object.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
        context.view_layer.update()
        pose = {}
        for bone in rig.pose.bones:
            pose[bone.name] = [list(bone.location), list(getattr(bone, poses.rotation_path(bone))), list(bone.scale)]
        location, rotation, _ = (poses.hand_matrix(rig).inverted() @ phone.matrix_world).decompose()
        relative = Matrix.LocRotScale(location, rotation, None)
        with open(poses.PHONE_FILE, "w", encoding="utf-8") as file:
            json.dump({"pose": pose, "phone": [list(row) for row in relative]}, file, indent=1)
        poses.main()
        set_up_view(rig)
        self.report({"INFO"}, "Đã lưu. Chuyển sang Godot để nó import lại arms_rig.glb.")
        return {"FINISHED"}


class NEH_OT_reset_phone(bpy.types.Operator):
    bl_idname = "neh.reset_phone"
    bl_label = "Về tư thế đã lưu"
    bl_description = "Bỏ các chỉnh sửa chưa lưu, về lại hold_phone đang dùng trong game"

    def execute(self, context):
        rig = bpy.data.objects[poses.RIG]
        if context.object is not None and context.object.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
        rig.animation_data.action = None
        rig.animation_data.action = bpy.data.actions["hold_phone"]
        context.scene.frame_set(1)
        context.view_layer.update()
        build_phone(rig, bpy.data.objects[poses.PHONE_SOCKET])
        set_up_view(rig)
        return {"FINISHED"}


class NEH_PT_phone(bpy.types.Panel):
    bl_label = "Cầm điện thoại (Đêm 0)"
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "NEH"

    def draw(self, context):
        col = self.layout.column(align=True)
        col.label(text="Numpad 0: nhìn bằng mắt người chơi")
        col.label(text="Xoay bone ngón tay, kéo handIK.R")
        col.label(text="Chọn Phone để dời / xoay máy")
        col.separator()
        col.operator(NEH_OT_save_phone.bl_idname, icon="FILE_TICK")
        col.operator(NEH_OT_reset_phone.bl_idname, icon="LOOP_BACK")


def main():
    poses.main()
    rig = bpy.data.objects[poses.RIG]
    rig.animation_data.action = bpy.data.actions["hold_phone"]
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()
    build_phone(rig, bpy.data.objects[poses.PHONE_SOCKET])
    eye_camera()
    for cls in (NEH_OT_save_phone, NEH_OT_reset_phone, NEH_PT_phone):
        bpy.utils.register_class(cls)
    if not bpy.app.background:
        set_up_view(rig)


main()
