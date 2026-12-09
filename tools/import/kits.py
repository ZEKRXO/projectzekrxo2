"""Copies the parts of Quaternius' CC0 kits the game uses into assets/:
Stylized Nature MegaKit -> assets/nature, Medieval Village MegaKit ->
assets/village. Textures are shrunk (the originals are 2-4K) and normal maps
dropped; the toon shaders don't use them.

Run: python3 -I tools/import/kits.py <nature glTF dir> <village glTF dir> <project dir>
"""
import json
import os
import shutil
import sys

from PIL import Image

NATURE = """CommonTree_1 CommonTree_2 CommonTree_3 CommonTree_4 CommonTree_5 Pine_1 Pine_2 Pine_3 Pine_4 Pine_5
Birch_1 Birch_2 Birch_3 GiantPine_1 GiantPine_2 GiantPine_3 TwistedTree_1 TwistedTree_2 TwistedTree_3
DeadTree_1 DeadTree_2 DeadTree_3 CherryBlossom_1 CherryBlossom_2 TallThick_1 TallThick_2
Bush_Common Bush_Common_Flowers Bush_Large Bush_Large_Flowers Bush_Long_1 Fern_1 Plant_1 Plant_2 Plant_7 Plant_1_Big
Flower_1_Group Flower_2_Group Flower_3_Group Flower_4_Group Flower_7_Group Clover_1 Grass_Wheat
Grass_Common_Short Grass_Common_Tall Grass_Wispy_Short
Rock_Big_1 Rock_Big_2 Rock_Medium_1 Rock_Medium_2 Rock_Medium_3 Rock_Medium_4
Pebble_Round_1 Pebble_Round_3 Pebble_Square_2 Mushroom_RedCap Mushroom_Common
RockPath_Round_Wide RockPath_Square_Wide""".split()

VILLAGE = """Wall_Plaster_Straight Wall_Plaster_Straight_Base Wall_Plaster_Door_Round Wall_Plaster_Door_Flat
Wall_Plaster_Window_Wide_Round Wall_Plaster_Window_Thin_Round Wall_Plaster_Window_Wide_Flat Wall_Plaster_WoodGrid
Wall_UnevenBrick_Straight Wall_UnevenBrick_Door_Round Wall_UnevenBrick_Window_Wide_Round Wall_UnevenBrick_Window_Thin_Round
Corner_Exterior_Brick Corner_Exterior_Wood Wall_BottomCover
Door_1_Round Door_2_Round Door_1_Flat DoorFrame_Round_Brick DoorFrame_Flat_WoodDark
Window_Wide_Round1 Window_Thin_Round1 Window_Wide_Flat1 WindowShutters_Wide_Round_Open WindowShutters_Thin_Round_Open
WindowShutters_Wide_Flat_Open
Roof_RoundTiles_4x4 Roof_RoundTiles_4x6 Roof_RoundTiles_4x8 Roof_RoundTiles_6x6 Roof_RoundTiles_6x8 Roof_RoundTiles_6x10
Roof_RoundTiles_8x8 Roof_RoundTiles_8x10 Roof_Front_Brick4 Roof_Front_Brick6 Roof_Front_Brick8 Roof_Tower_RoundTiles
Roof_Dormer_RoundTile Prop_Chimney Prop_Chimney2 Balcony_Simple_Straight Overhang_Plaster_Long
Prop_Crate Prop_Wagon Prop_WoodenFence_Single Prop_WoodenFence_Extension1 Prop_MetalFence_Simple Prop_Vine1 Prop_Vine2
Prop_Support Stairs_Exterior_Straight Floor_Brick Floor_UnevenBrick Floor_RedBrick""".split()


def shrink(src, dst, size):
    im = Image.open(src)
    if max(im.size) > size:
        im.thumbnail((size, size), Image.LANCZOS)
    im.save(dst, optimize=True)


def copy_kit(src_dir, names, out_dir, tex_size):
    os.makedirs(out_dir, exist_ok=True)
    images = set()
    for n in names:
        path = os.path.join(src_dir, n + ".gltf")
        if not os.path.exists(path):
            print("missing", n)
            continue
        g = json.load(open(path))
        # Drop normal maps (and the textures/images only they use).
        for m in g.get("materials", []):
            m.pop("normalTexture", None)
            m.pop("occlusionTexture", None)
            pbr = m.get("pbrMetallicRoughness", {})
            pbr.pop("metallicRoughnessTexture", None)
        used = set()
        for m in g.get("materials", []):
            t = m.get("pbrMetallicRoughness", {}).get("baseColorTexture")
            if t is not None:
                used.add(t["index"])
            t = m.get("emissiveTexture")
            if t is not None:
                used.add(t["index"])
        keep_tex = sorted(used)
        remap_tex = {old: new for new, old in enumerate(keep_tex)}
        textures = [g["textures"][i] for i in keep_tex] if "textures" in g else []
        keep_img = sorted({t["source"] for t in textures})
        remap_img = {old: new for new, old in enumerate(keep_img)}
        for t in textures:
            t["source"] = remap_img[t["source"]]
        if "images" in g:
            g["images"] = [g["images"][i] for i in keep_img]
        if textures:
            g["textures"] = textures
        else:
            g.pop("textures", None)
            g.pop("images", None)
            g.pop("samplers", None)
        for m in g.get("materials", []):
            pbr = m.get("pbrMetallicRoughness", {})
            if "baseColorTexture" in pbr:
                pbr["baseColorTexture"]["index"] = remap_tex[pbr["baseColorTexture"]["index"]]
            if "emissiveTexture" in m:
                m["emissiveTexture"]["index"] = remap_tex[m["emissiveTexture"]["index"]]
        for img in g.get("images", []):
            images.add(img["uri"])
        for b in g.get("buffers", []):
            shutil.copy(os.path.join(src_dir, b["uri"]), os.path.join(out_dir, b["uri"]))
        json.dump(g, open(os.path.join(out_dir, n + ".gltf"), "w"))
    for uri in sorted(images):
        shrink(os.path.join(src_dir, uri), os.path.join(out_dir, uri), tex_size)
    print(out_dir, len(names), "models,", len(images), "textures")


if __name__ == "__main__":
    nat, vil, proj = sys.argv[1], sys.argv[2], sys.argv[3]
    copy_kit(nat, NATURE, os.path.join(proj, "assets/nature"), 512)
    copy_kit(vil, VILLAGE, os.path.join(proj, "assets/village"), 512)
