#!/usr/bin/env python3
"""校验 SeedData.swift 的内置线路内容：里程、节点、坐标一致性。

用法：python3 support/validate_routes.py    （有错误时退出码为 1）

为什么需要它：线路是内置内容，节点里程与经纬度都是手工整理的，
一旦写错（里程倒序、坐标放到别的城市、坐标用错坐标系）就会在地图上
表现为"折线跑到错误的位置"。这里把可自动化的判断固化下来：

  E1 里程必须严格递增（同里程会产生零长段）
  E2 末节点里程必须等于线路总里程
  E3 经纬度必须在中国范围内（经度 73-136、纬度 3-54）
  E4 直线距离超过声明段长的 1.2 倍时，检查坐标或里程
  E5 段长大于 0 时，两点坐标不能完全相同
  E6 绘图表与地点一一对应，地点编号唯一，场景和图案有效
  W1 长于 20 公里的路段，直线距离 / 声明段长低于 0.15 时提示复核

章节线路由 SeedData 的 chapterSpecs 派生（坐标复用父线路），本脚本按同样的规则展开后一起校验。
"""

import argparse
import csv
import json
import math
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SEED = ROOT / "StepJoy/Features/Journey/Models/SeedData.swift"
ARTWORK = ROOT / "StepJoy/Shared/Artwork/TravelPlaces.json"
THEMES = {"forest", "river", "city", "ancient", "coast", "village", "lake", "meadow", "desert", "alpine"}

RATIO_WARN_LOW = 0.15
RATIO_ERROR_HIGH = 1.2

NODE_RE = re.compile(
    r'SeedNodeDefinition\(name:\s*"([^"]+)",\s*emoji:\s*"([^"]*)",\s*description:\s*"([^"]*)",'
    r'\s*distanceFromStart:\s*([\d.]+),\s*latitude:\s*([-\d.]+),\s*longitude:\s*([-\d.]+)\)'
)
SPEC_RE = re.compile(
    r'ChapterSpec\(parent:\s*"([^"]+)",\s*index:\s*(\d+),\s*count:\s*(\d+),\s*title:\s*"([^"]*)",\s*'
    r'startIndex:\s*(\d+),\s*endIndex:\s*(\d+)'
)


def haversine_km(a, b):
    r = 6371.0
    lat1, lon1 = math.radians(a[0]), math.radians(a[1])
    lat2, lon2 = math.radians(b[0]), math.radians(b[1])
    dlat = lat2 - lat1
    dlon = lon2 - lon1
    h = math.sin(dlat / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin(dlon / 2) ** 2
    return 2 * r * math.asin(math.sqrt(h))


def parse_base_routes(src):
    routes = []
    for block in re.split(r"\n\s*SeedRouteDefinition\(", src)[1:]:
        name = re.search(r'name:\s*"([^"]+)"', block)
        total = re.search(r'totalDistance:\s*([\d.]+)', block)
        difficulty = re.search(r'difficulty:\s*\.(\w+)', block)
        nodes = NODE_RE.findall(block)
        if not (name and total and difficulty and nodes):
            continue
        routes.append({
            "name": name.group(1),
            "total": float(total.group(1)),
            "difficulty": difficulty.group(1),
            "nodes": [
                {"name": n[0], "emoji": n[1], "desc": n[2], "d": float(n[3]),
                 "lat": float(n[4]), "lon": float(n[5])}
                for n in nodes
            ],
        })
    return routes


def expand_chapters(src, base_routes):
    """按 SeedData.chapterRoutes 的规则展开章节（节点坐标与父线路完全一致）。"""
    by_name = {r["name"]: r for r in base_routes}
    chapters = []
    for m in SPEC_RE.finditer(src):
        parent_name, index, count, title, start, end = (
            m.group(1), int(m.group(2)), int(m.group(3)), m.group(4), int(m.group(5)), int(m.group(6))
        )
        parent = by_name.get(parent_name)
        if not parent or not (start < end < len(parent["nodes"])) or not (1 <= index <= count):
            raise ValueError(f"{parent_name}·第{index}章 {title} 的父线路、章节编号或节点范围无效")
        nodes = [dict(n) for n in parent["nodes"][start:end + 1]]
        base = nodes[0]["d"] if nodes else 0.0
        for n in nodes:
            n["d"] -= base
        chapters.append({
            "name": f"{parent_name}·第{index}/{count}章 {title}",
            "total": nodes[-1]["d"] if nodes else 0.0,
            "nodes": nodes,
        })
    return chapters


def validate(route):
    errors, warnings = [], []
    nodes = route["nodes"]
    name = route["name"]
    if len(nodes) < 2:
        errors.append(f"{name}: 节点少于 2 个")
        return errors, warnings

    if nodes[0]["d"] != 0:
        errors.append(f"{name}: 首节点里程应为 0，实际 {nodes[0]['d'] / 1000:.1f} km")
    if abs(nodes[-1]["d"] - route["total"]) > 0.5:
        errors.append(
            f"{name}: 末节点里程 {nodes[-1]['d'] / 1000:.1f} km ≠ 总里程 {route['total'] / 1000:.1f} km"
        )

    for node in nodes:
        if not node["desc"].strip():
            errors.append(f"{name}/{node['name']}: 描述为空")
        if not (73 <= node["lon"] <= 136 and 3 <= node["lat"] <= 54):
            errors.append(f"{name}/{node['name']}: 坐标超出中国范围 ({node['lat']}, {node['lon']})")

    for i in range(len(nodes) - 1):
        a, b = nodes[i], nodes[i + 1]
        seg = b["d"] - a["d"]
        if seg <= 0:
            errors.append(f"{name}: 段 {a['name']}→{b['name']} 里程非递增（{seg / 1000:.1f} km）")
            continue
        straight = haversine_km((a["lat"], a["lon"]), (b["lat"], b["lon"]))
        if straight < 0.001:
            errors.append(f"{name}: 段 {a['name']}→{b['name']} 两点坐标完全相同")
            continue
        ratio = straight / (seg / 1000)
        if ratio > RATIO_ERROR_HIGH:
            errors.append(
                f"{name}: 段 {a['name']}→{b['name']} 直线 {straight:.1f} km > 声明 {seg / 1000:.1f} km"
                f"（比值 {ratio:.2f}，坐标疑似错误）"
            )
        elif ratio < RATIO_WARN_LOW and seg > 20000:
            warnings.append(
                f"{name}: 段 {a['name']}→{b['name']} 声明 {seg / 1000:.1f} km 但直线仅 {straight:.1f} km"
                f"（比值 {ratio:.2f}）"
            )
    return errors, warnings


def read_routes(src):
    # 只读字面量定义，跳过构造派生章节的 Swift 代码。格式变化导致漏读时直接报错。
    definitions = src.partition("private static let baseRoutes:")[2].partition("private static var chapterRoutes:")[0]
    base = parse_base_routes(definitions)
    if not base or len(base) != definitions.count("SeedRouteDefinition("):
        raise ValueError("基础线路定义没有完整解析，请检查 SeedData.swift 格式")
    if sum(len(r["nodes"]) for r in base) != definitions.count("SeedNodeDefinition("):
        raise ValueError("有节点未能解析，请检查名称、里程和坐标格式")
    chapters = expand_chapters(definitions, base)
    if len(chapters) != definitions.count("ChapterSpec("):
        raise ValueError("有章节未能解析，请检查 ChapterSpec 格式")
    return base, chapters


def validate_artwork(places):
    """保持节点原名和里程不变，章节与环线直接复用地点的画法。"""
    try:
        catalog = json.loads(ARTWORK.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        return [f"无法读取绘图表 {error}"]
    if not isinstance(catalog, list):
        return ["绘图表应为地点列表"]
    ids, names, errors = set(), set(), []
    for i, item in enumerate(catalog, 1):
        if not isinstance(item, dict) or any(
            not isinstance(item.get(key), str) or not item[key].strip()
            for key in ("name", "id", "theme", "motif")
        ):
            errors.append(f"绘图表第 {i} 项缺少名称、编号、场景或主图案")
            continue
        name, code = item["name"], item["id"]
        if name in names or code in ids or not re.fullmatch(r"P[0-9]{4}", code):
            errors.append(f"绘图表重名或编号无效 {name} {code}")
        names.add(name)
        ids.add(code)
        if item["theme"] not in THEMES:
            errors.append(f"未知绘图场景 {name} {item['theme']}")
        for field in ("features", "accents"):
            values = item.get(field)
            if not isinstance(values, list) or not all(isinstance(v, str) and v.strip() for v in values):
                errors.append(f"绘图表的 {field} 无效 {name}")
    errors.extend(f"缺少地点绘图资料 {name}" for name in sorted(set(places) - names))
    errors.extend(f"绘图资料没有匹配的地点 {name}" for name in sorted(names - set(places)))
    return errors


def main():
    parser = argparse.ArgumentParser(description="校验内置线路与章节")
    parser.add_argument("--csv", type=Path, help="校验通过后导出基础线路节点和 WGS-84 坐标")
    args = parser.parse_args()
    try:
        base, chapters = read_routes(SEED.read_text(encoding="utf-8"))
    except ValueError as error:
        print(f"校验失败，{error}", file=sys.stderr)
        return 1
    all_routes = base + chapters
    errors, warnings = [], []
    names, places = set(), {}
    for route in all_routes:
        if route["name"] in names:
            errors.append(f"线路重名 {route['name']}")
        names.add(route["name"])
        for node in route["nodes"]:
            point = (node["lat"], node["lon"])
            if places.setdefault(node["name"], point) != point:
                errors.append(f"同名地点坐标不一致 {node['name']}")
        e, w = validate(route)
        errors += e
        warnings += w

    errors += validate_artwork(places)
    total_km = sum(r["total"] for r in base) / 1000
    refs = sum(len(r["nodes"]) for r in all_routes)
    print(f"线路 {len(base)} 条基础 + {len(chapters)} 条章节 = {len(all_routes)} 条，基础线路合计 {total_km:.1f} km")
    print(f"节点引用 {refs} 个，唯一节点 {len(places)} 个\n")

    for w in warnings:
        print(f"  ⚠️  {w}")
    if warnings:
        print()
    for e in errors:
        print(f"  ❌ {e}")

    if errors:
        print(f"\n校验失败：{len(errors)} 个错误，{len(warnings)} 个警告")
        return 1
    if args.csv:
        with args.csv.open("w", encoding="utf-8-sig", newline="") as output:
            writer = csv.writer(output)
            writer.writerow(["route", "node", "lat_wgs84", "lon_wgs84", "distance_m"])
            for route in base:
                for node in route["nodes"]:
                    writer.writerow([route["name"], node["name"], node["lat"], node["lon"], node["d"]])
    print(f"校验通过：0 个错误，{len(warnings)} 个警告")
    return 0


if __name__ == "__main__":
    sys.exit(main())
