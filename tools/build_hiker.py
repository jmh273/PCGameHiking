"""產生登山者模型 assets/hiker/hiker.glb(自製)。用法:blender -b --python tools/build_hiker.py

每個部位的原點在關節上,由 scripts/trail/hiker.gd 擺動。Blender 的 +Y 是前方。
"""
import os

import bpy
from mathutils import Euler, Vector, noise

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "hiker", "hiker.glb")
bpy.ops.wm.read_factory_settings(use_empty=True)


def ball(at, size):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=14, location=at)
    bpy.context.object.scale = size
    return bpy.context.object


def tube(a, b, start, end, flat=1.0):
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cone_add(vertices=20, radius1=start, radius2=end, depth=(b - a).length, location=(a + b) / 2)
    o = bpy.context.object
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = (b - a).to_track_quat("Z", "Y")
    o.scale = (1, flat, 1)
    return o


def box(at, size, turn=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    o = bpy.context.object
    o.scale = size
    o.rotation_euler = Euler(turn)
    return o


def solid(name, material, pieces, voxel=0.014, smooth=6, faces=1400, folds=0.0, stretch=(1, 1, 1)):
    """把幾個基本形體融成一個平滑的部位,folds 為衣褶深度。"""
    bpy.ops.object.select_all(action="DESELECT")
    for piece in pieces:
        piece.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    o = bpy.context.object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.data.remesh_voxel_size = voxel
    bpy.ops.object.voxel_remesh()
    modifier = o.modifiers.new("s", "SMOOTH")
    modifier.iterations = smooth
    bpy.ops.object.modifier_apply(modifier="s")
    if folds:
        for v in o.data.vertices:
            p = Vector([v.co[i] * stretch[i] for i in range(3)])
            v.co += v.normal * folds * (noise.noise(p * 9) + 0.5 * noise.noise(p * 21))
    modifier = o.modifiers.new("d", "DECIMATE")
    modifier.ratio = min(1.0, faces / len(o.data.polygons))
    bpy.ops.object.modifier_apply(modifier="d")
    bpy.ops.object.shade_smooth()
    o.name = name
    o.data.materials.clear()
    o.data.materials.append(bpy.data.materials.get(material) or bpy.data.materials.new(material))
    return o


def part(name, pieces):
    bpy.ops.object.select_all(action="DESELECT")
    for piece in pieces:
        piece.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    bpy.context.object.name = name
    bpy.context.object.data.name = name


part("Body", [
    solid("a", "jacket", [ball((0, 0, 0.98), (0.175, 0.125, 0.12)), ball((0, 0.005, 1.14), (0.165, 0.12, 0.18)),
                          ball((0, 0.01, 1.32), (0.19, 0.125, 0.15)), ball((-0.15, 0, 1.40), (0.085, 0.085, 0.075)),
                          ball((0.15, 0, 1.40), (0.085, 0.085, 0.075)), tube((0, 0, 1.4), (0, 0.01, 1.53), 0.09, 0.07)],
          folds=0.012, stretch=(0.7, 0.7, 1.6), faces=3000),
    solid("b", "trousers", [ball((0, 0, 0.90), (0.165, 0.125, 0.11))], faces=500),
    solid("c", "skin", [ball((0, 0.012, 1.64), (0.076, 0.095, 0.112)), tube((0, 0, 1.48), (0, 0, 1.6), 0.05, 0.05),
                        ball((0, 0.108, 1.63), (0.014, 0.02, 0.022)), ball((0.078, 0.005, 1.63), (0.012, 0.022, 0.03)),
                        ball((-0.078, 0.005, 1.63), (0.012, 0.022, 0.03))], voxel=0.008, smooth=3, faces=1200),
    solid("d", "hair", [ball((0, -0.022, 1.655), (0.084, 0.09, 0.105))], voxel=0.01, faces=500),
    solid("e", "hat", [ball((0, 0, 1.715), (0.093, 0.108, 0.075)), tube((0, 0, 1.70), (0, 0, 1.712), 0.185, 0.165)],
          voxel=0.008, smooth=2, faces=1200, folds=0.006),
])
part("Pack", [
    solid("a", "pack", [box((0, -0.235, 1.20), (0.29, 0.19, 0.52)), ball((0, -0.24, 1.47), (0.15, 0.115, 0.075)),
                        ball((0, -0.335, 1.10), (0.12, 0.05, 0.14)), ball((-0.16, -0.22, 1.05), (0.045, 0.07, 0.11)),
                        ball((0.16, -0.22, 1.05), (0.045, 0.07, 0.11))], voxel=0.013, smooth=9, faces=2400, folds=0.012),
    solid("b", "strap", [tube((x, -0.13, 1.46), (x * 0.95, 0.09, 1.41), 0.025, 0.025) for x in (-0.105, 0.105)]
          + [tube((x * 0.95, 0.09, 1.41), (x * 1.15, 0.125, 1.18), 0.022, 0.018) for x in (-0.105, 0.105)]
          + [tube((x, -0.345, 1.44), (x, -0.335, 0.97), 0.012, 0.012) for x in (-0.07, 0.07)]
          + [box((0, 0.0, 0.985), (0.37, 0.27, 0.045))], voxel=0.008, smooth=2, faces=1800),
    solid("c", "mat", [tube((-0.21, -0.25, 0.90), (0.21, -0.25, 0.90), 0.062, 0.062)], faces=400),
])
part("Thigh", [solid("a", "trousers", [ball((0, 0, 0), (0.088, 0.095, 0.09)), tube((0, 0, 0), (0, 0.01, -0.43), 0.09, 0.064),
                                       ball((0, 0.01, -0.43), (0.064, 0.066, 0.06))], folds=0.012, stretch=(0.6, 0.6, 2), faces=900)])
part("Shin", [
    solid("a", "trousers", [ball((0, 0, 0), (0.063, 0.065, 0.06)), tube((0, 0, 0), (0, -0.01, -0.34), 0.066, 0.062)],
          folds=0.012, stretch=(0.6, 0.6, 2), faces=800),
    solid("b", "boots", [tube((0, -0.01, -0.30), (0, -0.005, -0.41), 0.054, 0.056), ball((0, 0.055, -0.415), (0.052, 0.125, 0.045)),
                         ball((0, -0.03, -0.41), (0.05, 0.06, 0.05))], voxel=0.009, smooth=3, faces=900),
    solid("c", "sole", [ball((0, 0.045, -0.448), (0.056, 0.14, 0.018))], voxel=0.008, smooth=1, faces=300),
])
part("Arm", [solid("a", "jacket", [ball((0, 0, 0), (0.07, 0.07, 0.07)), tube((0, 0, 0), (0, 0, -0.28), 0.066, 0.05),
                                   ball((0, 0, -0.28), (0.051, 0.051, 0.05))], folds=0.011, stretch=(0.6, 0.6, 2), faces=800)])
part("Forearm", [
    solid("a", "jacket", [ball((0, 0, 0), (0.05, 0.05, 0.05)), tube((0, 0, 0), (0, 0, -0.23), 0.05, 0.043)],
          folds=0.01, stretch=(0.6, 0.6, 2), faces=700),
    solid("b", "skin", [ball((0, 0.005, -0.275), (0.032, 0.042, 0.05)), ball((0, 0.035, -0.265), (0.014, 0.02, 0.03))],
          voxel=0.008, smooth=3, faces=400),
])
part("Pole", [solid("a", "pole", [tube((0, 0, 0.09), (0, 0, -1.0), 0.0095, 0.007)], voxel=0.005, smooth=0, faces=300),
              solid("b", "sole", [tube((0, 0, 0.12), (0, 0, -0.02), 0.017, 0.015), tube((0, 0, -0.93), (0, 0, -0.94), 0.035, 0.035)],
                    voxel=0.006, smooth=1, faces=400)])
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_texcoords=False)
print("##", {o.name: len(o.data.polygons) for o in bpy.data.objects})
