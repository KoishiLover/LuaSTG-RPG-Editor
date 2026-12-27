"""从 PIPOYA SampleMap 的 Tiled TSX 重新生成游戏和编辑器共用的 tilesets.json。"""
import json
import struct
import xml.etree.ElementTree as ET
from pathlib import Path

EDITOR = Path(__file__).resolve().parents[1]
BASE = "RPG/"
PIPOYA = "Pipoya RPG Tileset 32x32/SampleMap/"
RESOURCES = EDITOR.parent / "resources" / BASE
SOURCE = RESOURCES / PIPOYA
NAMES = {
    "base": "[Base]BaseChip_pipo",
    "grass": "[A]Grass_pipo",
    "dirt": "[A]Dirt_pipo",
    "flower": "[A]Flower_pipo",
    "wall_up": "[A]Wall-Up_pipo",
    "water": "[A]Water_pipo",
    "waterfall": "[A]WaterFall_pipo",
    "light_shadow": "LightShadow_pipo",
}


def read_tsx(key, name, display_name=None):
    root = ET.parse(SOURCE / (name + ".tsx")).getroot()
    image = root.find("image")
    if image is None or not (SOURCE / image.attrib["source"]).is_file():
        raise ValueError(f"{name}: 缺少图集图片")
    w, h = int(root.attrib["tilewidth"]), int(root.attrib["tileheight"])
    # Flower 的 TSX 仅声明了上半张，实际 PNG 下半张还包括草丛。
    with (SOURCE / image.attrib["source"]).open("rb") as png:
        header = png.read(24)
    if header[:8] != b"\x89PNG\r\n\x1a\n" or header[12:16] != b"IHDR":
        raise ValueError(f"{name}: PNG 文件头无效")
    width, height = struct.unpack(">II", header[16:24])
    columns, rows = width // w, height // h
    if (width % w or height % h or int(root.get("spacing", 0)) or int(root.get("margin", 0))):
        raise ValueError(f"{name}: 需要无间距的完整矩形图集")
    if columns != int(root.attrib["columns"]):
        raise ValueError(f"{name}: 图片列数与 TSX 不同，无法保持图块编号")
    data = {
        "id": key, "display_name": display_name or root.attrib["name"],
        "name": root.attrib["name"], "image": PIPOYA + image.attrib["source"],
        "tile_width": w, "tile_height": h, "columns": columns,
        "rows": rows, "tile_count": columns * rows,
    }
    declared = int(root.attrib["tilecount"])
    if declared != columns * rows:
        data["tsx_tile_count"] = declared
        print(f"{name}: TSX {declared} -> PNG {columns * rows}")
    if "backgroundcolor" in root.attrib:
        data["background_color"] = root.attrib["backgroundcolor"]

    types = root.findall("terraintypes/terrain")
    if types:
        data["terrains"] = [
            {"id": i, "name": t.attrib["name"], "tile": int(t.attrib["tile"])}
            for i, t in enumerate(types)
        ]
        # Tiled 的角顺序为左上、右上、左下、右下。-1 表示空角，0 是有效地形。
        data["terrain_corners"] = {
            t.attrib["id"]: [int(v) if v else -1 for v in t.attrib["terrain"].split(",")]
            for t in root.findall("tile[@terrain]")
        }
    return data


if __name__ == "__main__":
    # 显示名、组合图块和序列帧由编辑器配置维护，重新导入 TSX 时按 ID 保留。
    output = RESOURCES / "tilesets.json"
    by_id = {}
    if output.exists():
        previous = json.loads(output.read_text(encoding="utf-8-sig"))
        by_id = {entry["id"]: entry for entry in previous["tilesets"]}
    tilesets = []
    for key, name in NAMES.items():
        old = by_id.get(key, {})
        entry = read_tsx(key, name, old.get("display_name"))
        for field in ("stamps", "animation", "facings"):
            if field in old:
                entry[field] = old[field]
        tilesets.append(entry)
    # 林间斜光等手工配置的图集没有 PIPOYA 的 TSX，重新导入时原样保留。
    tilesets.extend(entry for key, entry in by_id.items() if key not in NAMES)
    config = {
        "base_path": BASE,
        "default": "base",
        "tilesets": tilesets,
    }
    output.write_text(json.dumps(config, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{len(config['tilesets'])} tilesets -> {output}")
