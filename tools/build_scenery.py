"""從 Poly Haven 的 CC0 素材產生遊戲用的植物貼片與岩石。

用法:blender -b --python tools/build_scenery.py -- <下載資料夾> [branches|trees|plants|rocks|textures ...]
輸出到 assets/nature/。下載時與 Poly Haven 提供的 MD5 比對。
"""
import hashlib
import json
import math
import os
import shutil
import sys
import urllib.request

import bpy
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree

ARGS = sys.argv[sys.argv.index("--") + 1:]
CACHE = os.path.abspath(ARGS[0])
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "nature")
TEXTURES = {"forest": "forrest_ground_01", "grass": "aerial_grass_rock", "rock": "rock_face_03",
            "scree": "rocks_ground_02", "path": "rocky_trail"}


def get(url):
    request = urllib.request.Request(url, headers={"User-Agent": "generic-client"})
    return urllib.request.urlopen(request, timeout=600).read()


def fetch(path, entry):
    target = os.path.join(CACHE, path)
    if not os.path.exists(target):
        data = get(entry["url"])
        if hashlib.md5(data).hexdigest() != entry["md5"]:
            raise RuntimeError("雜湊不符:" + path)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        with open(target, "wb") as file:
            file.write(data)
    return target


def load(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    path = os.path.join(CACHE, name, name + ".gltf")
    if not os.path.exists(path):
        entry = json.loads(get("https://api.polyhaven.com/files/" + name))["gltf"]["1k"]["gltf"]
        for part, item in entry["include"].items():
            fetch(f"{name}/{part}", item)
        fetch(f"{name}/{name}.gltf", entry)
    bpy.ops.import_scene.gltf(filepath=path)
    return {o.name: o for o in bpy.data.objects if o.type == "MESH"}


def flat_materials(gain=1.0, occlusion=0.6):
    """改成不受光的原色,乘上環境遮蔽,讓貼片保留枝葉間的深淺。"""
    for material in bpy.data.materials:
        if not material.use_nodes:
            continue
        nodes, links = material.node_tree.nodes, material.node_tree.links
        shader = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
        output = next((n for n in nodes if n.type == "OUTPUT_MATERIAL"), None)
        if not shader or not output:
            continue
        ao = nodes.new("ShaderNodeAmbientOcclusion")
        ao.inputs["Distance"].default_value = 0.35
        ao.samples = 8
        ramp = nodes.new("ShaderNodeMapRange")
        ramp.inputs["To Min"].default_value = 1.0 - occlusion
        links.new(ao.outputs["AO"], ramp.inputs["Value"])
        scale = nodes.new("ShaderNodeVectorMath")
        scale.operation = "SCALE"
        source = shader.inputs["Base Color"]
        if source.is_linked:
            links.new(source.links[0].from_socket, scale.inputs[0])
        else:
            scale.inputs[0].default_value = source.default_value[:3]
        multiply = nodes.new("ShaderNodeMath")
        multiply.operation = "MULTIPLY"
        multiply.inputs[1].default_value = gain
        links.new(ramp.outputs[0], multiply.inputs[0])
        links.new(multiply.outputs[0], scale.inputs["Scale"])
        emit = nodes.new("ShaderNodeEmission")
        links.new(scale.outputs[0], emit.inputs["Color"])
        alpha = shader.inputs["Alpha"]
        surface = emit.outputs[0]
        if alpha.is_linked:
            clear = nodes.new("ShaderNodeBsdfTransparent")
            mix = nodes.new("ShaderNodeMixShader")
            links.new(alpha.links[0].from_socket, mix.inputs[0])
            links.new(clear.outputs[0], mix.inputs[1])
            links.new(emit.outputs[0], mix.inputs[2])
            surface = mix.outputs[0]
        links.new(surface, output.inputs["Surface"])


def render(name, center, right, up, width, height, pixels):
    """正交拍攝:right、up 是畫面的右與上,寬高單位公尺。"""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = False
    scene.cycles.transparent_max_bounces = 32
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = pixels
    scene.render.resolution_y = round(pixels * height / width)
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    right, up = Vector(right).normalized(), Vector(up).normalized()
    toward = right.cross(up)
    camera = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(camera)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = max(width, height)
    camera.data.clip_end = 200
    from mathutils import Matrix
    basis = Matrix((right, up, toward)).transposed().to_4x4()
    camera.matrix_world = Matrix.Translation(Vector(center) + toward * 60) @ basis
    scene.camera = camera
    scene.render.filepath = os.path.join(OUT, name)
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(camera)
    bleed(os.path.join(OUT, name))


def bleed(path):
    """把邊緣顏色往透明處擴散,避免縮小時出現黑邊。"""
    image = bpy.data.images.load(path, check_existing=False)
    image.alpha_mode = "CHANNEL_PACKED"
    w, h = image.size
    data = np.empty(w * h * 4, np.float32)
    image.pixels.foreach_get(data)
    data = data.reshape(h, w, 4)
    # 部分草穗的模型缺少透明資訊,拍出來是全黑,直接去掉。
    data[..., 3][data[..., :3].max(-1) < 0.09] = 0
    solid = data[..., 3] > 0.35
    color = data[..., :3] * solid[..., None]
    mean = data[solid][:, :3].mean(0)
    weight = solid.astype(np.float32)
    for _ in range(12):
        total, count = color.copy(), weight.copy()
        for axis in (0, 1):
            for shift in (1, -1):
                total += np.roll(color, shift, axis)
                count += np.roll(weight, shift, axis)
        fresh = (weight == 0) & (count > 0)
        color[fresh] = total[fresh] / count[fresh][:, None]
        weight[fresh] = 1
    color[weight == 0] = mean
    data[..., :3] = color
    image.pixels.foreach_set(data.reshape(-1))
    image.filepath_raw = path
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)


def small_copy(source, name, size=512):
    """縮小並另存成 PNG(Godot 解不開 Blender 寫出的 JPEG)。"""
    image = bpy.data.images.load(source)
    image.scale(size, size)
    settings = bpy.context.scene.render.image_settings
    settings.file_format = "PNG"
    settings.color_mode = "RGB"
    bpy.context.scene.view_settings.view_transform = "Standard"
    image.save_render(os.path.join(OUT, name))
    bpy.data.images.remove(image)


def components(obj, slots):
    """指定材質的面所形成的連通塊:回傳每個頂點的塊編號(-1 為不屬於)。"""
    mesh = obj.data
    slot = np.empty(len(mesh.polygons), np.int32)
    mesh.polygons.foreach_get("material_index", slot)
    loops = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", loops)
    start = np.empty(len(mesh.polygons), np.int32)
    mesh.polygons.foreach_get("loop_start", start)
    count = np.empty(len(mesh.polygons), np.int32)
    mesh.polygons.foreach_get("loop_total", count)
    points = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", points)
    points = points.reshape(-1, 3)
    # 貼圖接縫會把同一根枝條切開,先以座標合併。
    _, merged = np.unique(np.round(points, 4), axis=0, return_inverse=True)
    merged = merged.reshape(-1)
    label = np.arange(merged.max() + 1)
    face = np.isin(slot, slots)
    a, b = [], []
    for k in range(1, int(count[face].max())):
        ok = face & (count > k)
        a.append(merged[loops[start[ok]]])
        b.append(merged[loops[start[ok] + k]])
    a, b = np.concatenate(a), np.concatenate(b)
    while True:
        low = np.minimum(label[a], label[b])
        new = label.copy()
        np.minimum.at(new, a, low)
        np.minimum.at(new, b, low)
        new = new[new]
        if (new == label).all():
            break
        label = new
    used = np.zeros(len(points), bool)
    first = loops[np.repeat(start[face], count[face]) + np.concatenate([np.arange(c) for c in count[face]])]
    used[first] = True
    return points, np.where(used, label[merged], -1), slot, start, loops


def branches():
    """每張一根枝條:根部在左邊中央,向右伸展,由上往下看。"""
    objects = load("fir_sapling_medium")
    obj = objects["fir_sapling_medium_a_LOD0"]
    names = [s.material.name for s in obj.material_slots]
    bark = [i for i, n in enumerate(names) if n.endswith("_branches")]
    points, label, slot, start, loops = components(obj, bark)
    found = []
    for k in np.unique(label[label >= 0]):
        p = points[label == k]
        radius = np.hypot(p[:, 0], p[:, 1])
        length = radius.max() - radius.min()
        if length > 1.1 and np.ptp(p[:, 2]) < 2.0:
            found.append((k, length, p))
    found.sort(key=lambda f: -f[1])
    print("##", len(found), "根枝條", [round(f[1], 2) for f in found[:12]])
    owner = np.flatnonzero(label >= 0)
    tree = KDTree(len(owner))
    for i, v in enumerate(owner):
        tree.insert(points[v], i)
    tree.balance()
    corner = loops[start]
    face_owner = np.full(len(start), -1)
    cache = {}
    for i, v in enumerate(corner):
        key = tuple(np.round(points[v] * 25).astype(int))
        if key not in cache:
            _, index, _ = tree.find(points[v])
            cache[key] = label[owner[index]]
        face_owner[i] = cache[key]
    flat_materials(1.15)
    for o in objects.values():
        o.hide_render = True
    import bmesh
    for n, pick in enumerate((0, 2, 5, 8)):
        k, _, p = found[min(pick, len(found) - 1)]
        copy = obj.copy()
        copy.data = obj.data.copy()
        bpy.context.scene.collection.objects.link(copy)
        copy.hide_render = False
        bm = bmesh.new()
        bm.from_mesh(copy.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.faces[i] for i in np.flatnonzero(face_owner != k)], context="FACES")
        bm.to_mesh(copy.data)
        bm.free()
        radius = np.hypot(p[:, 0], p[:, 1])
        root, tip = p[radius.argmin()], p[radius.argmax()]
        along = Vector(tip - root).normalized()
        side = Vector((0, 0, 1)).cross(along).normalized()
        length = float(np.linalg.norm(tip - root)) * 1.35
        center = Vector(root) + along * length / 2
        render(f"branch_{n}.png", center, along, side, length, length / 2, 512)
        bpy.data.objects.remove(copy)


    sheet = np.zeros((512, 1024, 4), np.float32)
    for n in range(4):
        path = os.path.join(OUT, f"branch_{n}.png")
        image = bpy.data.images.load(path)
        data = np.empty(256 * 512 * 4, np.float32)
        image.pixels.foreach_get(data)
        sheet[n // 2 * 256:n // 2 * 256 + 256, n % 2 * 512:n % 2 * 512 + 512] = data.reshape(256, 512, 4)
        os.remove(path)
    image = bpy.data.images.new("branches", 1024, 512, alpha=True)
    image.pixels.foreach_set(sheet.reshape(-1))
    image.filepath_raw = os.path.join(OUT, "branches.png")
    image.file_format = "PNG"
    image.save()


def trees():
    """遠處用的整棵樹側面。"""
    objects = load("fir_tree_01")
    flat_materials(1.15, 0.75)
    for n, letter in enumerate("ab"):
        obj = objects[f"fir_tree_01_{letter}_LOD0"]
        for o in objects.values():
            o.hide_render = o is not obj
        obj.location = (0, 0, 0)
        bpy.context.view_layer.update()
        box = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
        height = max(c.z for c in box)
        render(f"tree_{n}.png", (0, 0, height / 2), (1, 0, 0), (0, 0, 1), height / 2, height, 256)


    small_copy(os.path.join(CACHE, "fir_tree_01/textures/fir_tree_01_trunk_a_diff_1k.jpg"), "bark.png")


def scatter(objects, names, seed, spread, count, scale):
    rng = np.random.default_rng(seed)
    for i in range(count):
        copy = objects[names[i % len(names)]].copy()
        bpy.context.scene.collection.objects.link(copy)
        copy.hide_render = False
        copy.location = (rng.normal(0, spread), rng.uniform(-0.15, 0.15), 0)
        copy.rotation_mode = "XYZ"
        copy.rotation_euler = (rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), rng.uniform(0, 6.28))
        s = scale * rng.uniform(0.75, 1.25)
        copy.scale = (s, s, s)


def plants():
    for name, source, match, args, size in (
            ("grass_0", "grass_medium_01", "_mid_", (1, 0.14, 26, 1.5), (0.8, 0.4)),
            ("grass_1", "grass_medium_02", "_", (2, 0.13, 16, 0.9), (0.8, 0.4)),
            ("fern", "fern_02", "_", (3, 0.12, 3, 1.0), (1.2, 0.6)),
            ("shrub", "searsia_lucida", "_LOD0", (4, 0.55, 5, 0.75), (3.0, 1.5))):
        objects = load(source)
        flat_materials(1.2)
        for o in objects.values():
            o.hide_render = True
        names = [n for n in objects if match in n]
        if name == "shrub":
            names = [n for n in names if n[15] in "cdef"]
        scatter(objects, names, *args)
        render(name + ".png", (0, 0, size[1] / 2), (1, 0, 0), (0, 0, 1), *size, 512)


def rocks():
    for source, picks in (("rock_moss_set_01", ("rock01", "rock04")), ("rock_moss_set_02", ("rock10", "rock13"))):
        objects = load(source)
        for name, obj in objects.items():
            if not name.endswith(picks):
                bpy.data.objects.remove(obj)
                continue
            obj.location = (0, 0, 0)
            bpy.context.view_layer.objects.active = obj
            modifier = obj.modifiers.new("less", "DECIMATE")
            modifier.ratio = 420 / len(obj.data.polygons)
            bpy.ops.object.modifier_apply(modifier="less")
        # 貼圖另存:模型檔只留形狀,材質由遊戲端套用。
        small_copy(os.path.join(CACHE, source, "textures", source + "_diff_1k.jpg"), source + ".png")
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, source + ".glb"), export_image_format="NONE")


def textures():
    for name, source in TEXTURES.items():
        maps = json.loads(get("https://api.polyhaven.com/files/" + source))
        for kind, suffix in (("Diffuse", ""), ("nor_gl", "_normal")):
            shutil.copy(fetch(f"tex/{source}_{kind}.jpg", maps[kind]["1k"]["jpg"]), os.path.join(OUT, name + suffix + ".jpg"))


os.makedirs(OUT, exist_ok=True)
for step in ARGS[1:] or ("textures", "rocks", "plants", "branches", "trees"):
    globals()[step]()
print("## 完成", ARGS[1:])
