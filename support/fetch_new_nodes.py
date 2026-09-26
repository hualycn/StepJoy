#!/usr/bin/env python3
"""为新增线路节点获取坐标（WGS-84，来源 OSM Photon），并生成可粘贴的 Swift 代码。

用法：python3 support/fetch_new_nodes.py [--refresh]

设计要点：
- 只用 OSM Photon（无需 Key、返回中文名、坐标为 WGS-84），每个查询带锚点偏置；
- 每个节点做三重校验：名称匹配、城市/地区关键词匹配、到锚点距离在允许半径内；
- 查询结果全部缓存到 support/geocode_cache.json，重复运行不再打网络；
- 里程按"沿节点直线距离归一化到官方总里程"生成，保证 里程 ≥ 直线距离（校验器要求）。
"""

import json
import math
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CACHE = ROOT / "support/geocode_cache.json"
OUT_CSV = ROOT / "support/new_nodes_wgs84.csv"
UA = {"User-Agent": "StepJoy-seed-tool/1.0 (offline app seed content)"}

# route: 线路名；total_km: 官方/公开总里程；anchor/radius: 锚点与允许半径（做误匹配校验）
ROUTES = [
    {
        "route": "北京中轴线", "emoji": "🏛️", "difficulty": "easy", "total_km": 7.8,
        "anchor": (39.905, 116.395), "radius_km": 12,
        "must": ["北京"],
        "check": "lat_desc",
        "summary": "从钟鼓楼到永定门，一条线穿过元明清三朝的都城中轴，7.8 公里装下半个北京。",
        "nodes": [
            ("钟鼓楼", "北京鼓楼 东城区", ["鼓楼"]),
            ("景山·万春亭", "景山公园 北京", ["景山"]),
            ("故宫·神武门", "故宫博物院 北京", ["故宫", "紫禁城"]),
            ("天安门", "天安门 北京", ["天安门"]),
            ("前门·正阳门", "正阳门 北京", ["正阳门", "前门"]),
            ("天桥", "天桥 北京 西城区", ["天桥"]),
            ("先农坛", "先农坛 北京", ["先农坛"]),
            ("永定门", "永定门 北京", ["永定门"]),
        ],
    },
    {
        "route": "西安城墙环线", "emoji": "🏯", "difficulty": "easy", "total_km": 13.7,
        "anchor": (34.265, 108.945), "radius_km": 8,
        "must": ["西安"],
        "check": "loop",
        "summary": "绕明代城墙走一整圈，十三点七公里，四座城门与护城河一路相伴。",
        "nodes": [
            ("永宁门·南门", "西安 永宁门", ["永宁门"]),
            ("文昌门", "西安 文昌门", ["文昌门"]),
            ("和平门", "西安 和平门 环城南路", ["和平门"]),
            ("朱雀门", "西安 朱雀门", ["朱雀门"]),
            ("含光门", "西安 含光门", ["含光门"]),
            ("安定门·西门", "西安 安定门", ["安定门"]),
            ("安远门·北门", "西安 安远门", ["安远门"]),
            ("长乐门·东门", "西安 长乐门", ["长乐门"]),
        ],
    },
    {
        "route": "西湖环湖", "emoji": "🌊", "difficulty": "easy", "total_km": 12.0,
        "anchor": (30.245, 120.140), "radius_km": 8,
        "must": ["杭州"],
        "check": "loop",
        "summary": "沿西湖走一圈，断桥、苏堤、雷峰塔、柳浪闻莺依次入画，十二公里走完西湖十景。",
        "nodes": [
            ("断桥残雪", "断桥 杭州 西湖", ["断桥"]),
            ("平湖秋月", "平湖秋月 杭州", ["平湖秋月"]),
            ("曲院风荷", "曲院风荷 杭州", ["曲院风荷"]),
            ("苏堤春晓", "苏堤 杭州", ["苏堤"]),
            ("花港观鱼", "花港观鱼 杭州", ["花港观鱼"]),
            ("雷峰塔", "雷峰塔 杭州", ["雷峰塔"]),
            ("柳浪闻莺", "柳浪闻莺 杭州", ["柳浪闻莺"]),
            ("涌金门·湖滨", "涌金门 杭州", ["涌金门", "涌金"]),
        ],
    },
    {
        "route": "苏州环古城河", "emoji": "🏮", "difficulty": "easy", "total_km": 15.5,
        "anchor": (31.305, 120.620), "radius_km": 8,
        "must": ["苏州"],
        "check": "loop",
        "summary": "沿古城河步道绕苏州老城一圈，阊门、盘门、平门串起两千五百年水城格局。",
        "nodes": [
            ("阊门", "苏州 阊门", ["阊门"]),
            ("平门", "苏州 平门", ["平门"]),
            ("齐门", "苏州 齐门", ["齐门"]),
            ("娄门", "苏州 娄门", ["娄门"]),
            ("相门", "苏州 相门", ["相门"]),
            ("葑门", "苏州 葑门", ["葑门"]),
            ("觅渡桥", "苏州 觅渡桥", ["觅渡桥"]),
            ("盘门", "苏州 盘门", ["盘门"]),
            ("胥门", "苏州 胥门", ["胥门"]),
            ("金门", "苏州 金门", ["金门"]),
        ],
    },
    {
        "route": "成都锦江绿道", "emoji": "🎋", "difficulty": "easy", "total_km": 8.0,
        "anchor": (30.640, 104.090), "radius_km": 10,
        "must": ["成都"],
        "check": "none",
        "summary": "从合江亭沿锦江东行到东湖公园，穿过九眼桥与望江楼，成都人最爱的夜跑河岸。",
        "nodes": [
            ("合江亭", "成都 合江亭", ["合江亭"]),
            ("九眼桥", "成都 九眼桥", ["九眼桥"]),
            ("东门码头", "成都 东门码头", ["东门码头", "东门"]),
            ("望江楼公园", "成都 望江楼公园", ["望江楼"]),
            ("东湖公园", "成都 东湖公园", ["东湖公园"]),
        ],
    },
    {
        "route": "深圳湾海滨", "emoji": "🌴", "difficulty": "easy", "total_km": 15.0,
        "anchor": (22.500, 113.950), "radius_km": 15,
        "must": ["深圳"],
        "check": "lon_desc",
        "summary": "从红树林一路走到海上世界，深圳湾对岸就是香港，十五公里滨海骑行与慢跑带。",
        "nodes": [
            ("红树林", "红树林 深圳 福田", ["红树林"]),
            ("深圳湾体育中心", "深圳湾体育中心", ["深圳湾体育中心", "春茧"]),
            ("人才公园", "深圳 人才公园", ["人才公园"]),
            ("后海中心河", "深圳 后海", ["后海"]),
            ("海上世界", "深圳 海上世界", ["海上世界"]),
        ],
    },
    {
        "route": "厦门环岛路", "emoji": "🏖️", "difficulty": "easy", "total_km": 18.0,
        "anchor": (24.450, 118.120), "radius_km": 18,
        "must": ["厦门"],
        "check": "lon_desc",
        "summary": "沿环岛路从演武大桥骑到会展中心，白城沙滩、曾厝垵、椰风寨串成一条海岸线。",
        "nodes": [
            ("演武大桥", "厦门 演武大桥", ["演武大桥"]),
            ("白城沙滩", "厦门 白城沙滩", ["白城"]),
            ("曾厝垵", "厦门 曾厝垵", ["曾厝垵"]),
            ("黄厝海滩", "厦门 黄厝", ["黄厝"]),
            ("椰风寨", "厦门 椰风寨", ["椰风寨"]),
            ("会展中心", "厦门国际会展中心", ["会展中心"]),
        ],
    },
]


def load_cache():
    if CACHE.exists():
        return json.loads(CACHE.read_text(encoding="utf-8"))
    return {}


def save_cache(cache):
    CACHE.write_text(json.dumps(cache, ensure_ascii=False, indent=1), encoding="utf-8")


def photon(query, anchor, cache, refresh=False):
    key = f"{query}|{anchor[0]:.3f},{anchor[1]:.3f}"
    if key in cache and not refresh:
        return cache[key]
    url = "https://photon.komoot.io/api/?" + urllib.parse.urlencode({
        "q": query, "limit": 8, "lat": anchor[0], "lon": anchor[1],
    })
    try:
        req = urllib.request.Request(url, headers=UA)
        with urllib.request.urlopen(req, timeout=25) as resp:
            features = json.load(resp).get("features", [])
    except Exception as exc:
        print(f"    ! 查询失败 {query}: {type(exc).__name__} {exc}")
        features = []
    cache[key] = features
    time.sleep(1.1)
    return features


def normalize(text):
    for ch in " ·（）()　":
        text = text.replace(ch, "")
    return text.lower()


def haversine_km(a, b):
    r = 6371.0
    lat1, lon1 = math.radians(a[0]), math.radians(a[1])
    lat2, lon2 = math.radians(b[0]), math.radians(b[1])
    h = (math.sin((lat2 - lat1) / 2) ** 2
         + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2)
    return 2 * r * math.asin(math.sqrt(h))


def pick(features, node_name, tokens, route_must, anchor, radius_km):
    """按名称/关键词/距离三重校验挑选候选，返回 (lat, lon, 说明) 或 None。"""
    best = None
    for f in features:
        p = f.get("properties", {})
        coords = f.get("geometry", {}).get("coordinates")
        if not coords:
            continue
        lon, lat = coords[0], coords[1]
        haystack = " ".join(str(p.get(k, "")) for k in
                            ("name", "city", "state", "county", "district", "street", "locality"))
        hay = normalize(haystack)
        if not any(normalize(t) in hay for t in tokens):
            continue
        if route_must and not any(normalize(m) in hay for m in route_must):
            continue
        dist = haversine_km(anchor, (lat, lon))
        if dist > radius_km:
            continue
        score = (dist, 0 if normalize(node_name) == normalize(str(p.get("name", ""))) else 1)
        if best is None or score < best[0]:
            best = (score, lat, lon, f"{p.get('name', '')} / {p.get('city', '')}",
                    p.get("osm_key", ""), p.get("osm_value", ""), dist)
    if not best:
        return None
    _, lat, lon, label, key, value, dist = best
    return (lat, lon, label, key, value, dist)


def geometry_problem(check, picked):
    """几何校验：线性线路主轴必须单调，环线节点必须真的绕中心一圈。"""
    pts = [p for p in picked if p]
    if check == "none" or len(pts) < 3:
        return None
    if check in ("lat_desc", "lat_asc", "lon_desc", "lon_asc"):
        axis = 0 if check.startswith("lat") else 1
        desc = check.endswith("desc")
        for i in range(1, len(pts)):
            step = pts[i][axis] - pts[i - 1][axis]
            if (desc and step > 0.0002) or (not desc and step < -0.0002):
                return (f"主轴不单调：第 {i + 1} 个节点反向偏移约 {abs(step) * 111:.2f} km"
                        f"（很可能取到了同名异地）")
        return None
    if check == "loop":
        cy = sum(p[1] for p in pts) / len(pts)
        cx = sum(p[0] for p in pts) / len(pts)
        radii = [haversine_km((cx, cy), p) for p in pts]
        angles = [math.degrees(math.atan2(p[0] - cx, p[1] - cy)) for p in pts]
        total = 0.0
        for i in range(1, len(angles)):
            delta = angles[i] - angles[i - 1]
            while delta > 180:
                delta -= 360
            while delta < -180:
                delta += 360
            total += delta
        if abs(total) < 270:
            return f"环线角度累计仅 {total:.0f}°，节点未绕行一周（顺序或坐标有误）"
        spread = (max(radii) - min(radii)) / max(radii)
        if spread > 0.5:
            return (f"环线半径差异过大（{min(radii):.1f}–{max(radii):.1f} km），"
                    f"可能有节点取到了错误位置")
        return None
    return None


def wgs_to_gcj(lat, lon):
    """WGS-84 → GCJ-02（与 support/convert_wgs_to_gcj.py 使用同一套标准算法）。"""
    a, ee = 6378245.0, 0.00669342162296594323
    if not (73.66 < lon < 135.05 and 3.86 < lat < 53.55):
        return lat, lon

    def transform_lat(x, y):
        ret = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * math.sqrt(abs(x))
        ret += (20.0 * math.sin(6.0 * x * math.pi) + 20.0 * math.sin(2.0 * x * math.pi)) * 2.0 / 3.0
        ret += (20.0 * math.sin(y * math.pi) + 40.0 * math.sin(y / 3.0 * math.pi)) * 2.0 / 3.0
        ret += (160.0 * math.sin(y / 12.0 * math.pi) + 320 * math.sin(y * math.pi / 30.0)) * 2.0 / 3.0
        return ret

    def transform_lon(x, y):
        ret = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * math.sqrt(abs(x))
        ret += (20.0 * math.sin(6.0 * x * math.pi) + 20.0 * math.sin(2.0 * x * math.pi)) * 2.0 / 3.0
        ret += (20.0 * math.sin(x * math.pi) + 40.0 * math.sin(x / 3.0 * math.pi)) * 2.0 / 3.0
        ret += (150.0 * math.sin(x / 12.0 * math.pi) + 300.0 * math.sin(x / 30.0 * math.pi)) * 2.0 / 3.0
        return ret

    dlat = transform_lat(lon - 105.0, lat - 35.0)
    dlon = transform_lon(lon - 105.0, lat - 35.0)
    rad_lat = lat / 180.0 * math.pi
    magic = math.sin(rad_lat)
    magic = 1 - ee * magic * magic
    sqrt_magic = math.sqrt(magic)
    dlat = (dlat * 180.0) / ((a * (1 - ee)) / (magic * sqrt_magic) * math.pi)
    dlon = (dlon * 180.0) / (a / sqrt_magic * math.cos(rad_lat) * math.pi)
    return lat + dlat, lon + dlon


def main():
    refresh = "--refresh" in sys.argv
    cache = load_cache()
    rows, problems = [], []
    for spec in ROUTES:
        print(f"\n■ {spec['route']}（官方约 {spec['total_km']} km，{len(spec['nodes'])} 个节点）")
        picked = []
        for name, query, tokens in spec["nodes"]:
            got = pick(photon(query, spec["anchor"], cache, refresh),
                       name, tokens, spec["must"], spec["anchor"], spec["radius_km"])
            if not got:
                problems.append(f"{spec['route']} / {name}（查询：{query}）")
                print(f"   ❌ {name:<14} 未找到合规候选")
                picked.append(None)
                continue
            lat, lon, label, key, value, dist = got
            picked.append((lat, lon))
            print(f"   ✅ {name:<14} {lat:.5f},{lon:.5f}  {label}  [{key}={value}] 距锚点 {dist:.1f} km")

        # 几何校验：拦截"同名异地"这类误匹配
        problem = geometry_problem(spec.get("check", "none"), picked)
        if problem:
            problems.append(f"{spec['route']}：{problem}")
            print(f"   ⚠️  几何校验未通过：{problem}")

        # 里程：按沿节点直线距离归一化到官方总里程（保证 里程 ≥ 直线距离）
        sequence = [(idx, coords) for idx, coords in enumerate(picked) if coords]
        if len(sequence) < 2:
            problems.append(f"{spec['route']}：可用节点不足 2 个")
            continue
        cum = [0.0]
        for i in range(1, len(sequence)):
            cum.append(cum[-1] + haversine_km(sequence[i - 1][1], sequence[i][1]))
        straight_total = cum[-1]
        if straight_total > spec["total_km"]:
            problems.append(
                f"{spec['route']}：节点直线总长 {straight_total:.1f} km 已超过官方里程 {spec['total_km']} km，需复核")
        scale = spec["total_km"] / straight_total if straight_total > 0 else 1.0
        for order, (idx, coords) in enumerate(sequence):
            lat, lon = coords
            g_lat, g_lon = wgs_to_gcj(lat, lon)
            rows.append({
                "route": spec["route"], "node": spec["nodes"][idx][0], "order": idx,
                "wgs_lat": lat, "wgs_lon": lon, "gcj_lat": g_lat, "gcj_lon": g_lon,
                "distance_m": int(round(cum[order] * scale * 1000)),
            })
        print(f"   ↳ 节点直线合计 {straight_total:.2f} km，按官方 {spec['total_km']} km 归一化（系数 {scale:.2f}）")

    OUT_CSV.parent.mkdir(parents=True, exist_ok=True)
    with OUT_CSV.open("w", encoding="utf-8") as fh:
        fh.write("route,node,lat_wgs84,lon_wgs84,lat_gcj02,lon_gcj02,distance_m\n")
        for r in rows:
            fh.write(f"{r['route']},{r['node']},{r['wgs_lat']:.6f},{r['wgs_lon']:.6f},"
                     f"{r['gcj_lat']:.6f},{r['gcj_lon']:.6f},{r['distance_m']}\n")
    save_cache(cache)

    print(f"\n共 {len(rows)} 个节点写入 {OUT_CSV.relative_to(ROOT)}")
    if problems:
        print("\n需要人工复核：")
        for p in problems:
            print(f"  - {p}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
