#!/usr/bin/env python3
"""一次性脚本：把 routes_coordinates.csv 与 SeedData.swift 中的 WGS-84 坐标批量转换为 GCJ-02。
仅用于方案 B 迁移；运行后可删除。
"""
import math
import re
from pathlib import Path

ROOT = Path("/Users/sunhualei/projects/StepJoy")
CSV_PATH = ROOT / "support/routes_coordinates.csv"
SEED_PATH = ROOT / "StepJoy/Models/SeedData.swift"

# ---- 标准 GCJ-02 偏置算法 ----
A = 6378245.0
EE = 0.00669342162296594323

def _tlat(x, y):
    ret = -100.0 + 2.0*x + 3.0*y + 0.2*y*y + 0.1*x*y + 0.2*math.sqrt(abs(x))
    ret += (20.0*math.sin(6.0*x*math.pi) + 20.0*math.sin(2.0*x*math.pi)) * 2.0/3.0
    ret += (20.0*math.sin(y*math.pi) + 40.0*math.sin(y/3.0*math.pi)) * 2.0/3.0
    ret += (160.0*math.sin(y/12.0*math.pi) + 320.0*math.sin(y*math.pi/30.0)) * 2.0/3.0
    return ret

def _tlng(x, y):
    ret = 300.0 + x + 2.0*y + 0.1*x*x + 0.1*x*y + 0.1*math.sqrt(abs(x))
    ret += (20.0*math.sin(6.0*x*math.pi) + 20.0*math.sin(2.0*x*math.pi)) * 2.0/3.0
    ret += (20.0*math.sin(x*math.pi) + 40.0*math.sin(x/3.0*math.pi)) * 2.0/3.0
    ret += (150.0*math.sin(x/12.0*math.pi) + 300.0*math.sin(x/30.0*math.pi)) * 2.0/3.0
    return ret

def wgs_to_gcj(lat, lon):
    # 境内节点全部转换；境外/海疆点不做偏置
    if not (73.66 < lon < 135.05 and 3.86 < lat < 53.55):
        return lat, lon
    dlat = _tlat(lon - 105.0, lat - 35.0)
    dlng = _tlng(lon - 105.0, lat - 35.0)
    r = lat / 180.0 * math.pi
    magic = math.sin(r)
    magic = 1 - EE * magic * magic
    sm = math.sqrt(magic)
    dlat = (dlat * 180.0) / ((A * (1 - EE)) / (magic * sm) * math.pi)
    dlng = (dlng * 180.0) / (A / sm * math.cos(r) * math.pi)
    return lat + dlat, lon + dlng

# ---- 1. 转换 CSV ----
def convert_csv():
    lines = CSV_PATH.read_text(encoding="utf-8").splitlines()
    out = [lines[0]]  # 表头
    converted = 0
    for line in lines[1:]:
        if not line.strip():
            continue
        parts = line.split(",")
        # route,node,lat,lon,distance_m,precision
        lat = float(parts[2]); lon = float(parts[3])
        glat, glon = wgs_to_gcj(lat, lon)
        parts[2] = f"{glat:.6f}"
        parts[3] = f"{glon:.6f}"
        out.append(",".join(parts))
        converted += 1
    CSV_PATH.write_text("\n".join(out) + "\n", encoding="utf-8")
    print(f"[csv] {converted} rows converted -> {CSV_PATH}")

# ---- 2. 转换 SeedData.swift ----
PATTERN = re.compile(
    r"latitude:\s*([0-9.]+)\s*,\s*longitude:\s*([0-9.]+)"
)

def convert_seed():
    text = SEED_PATH.read_text(encoding="utf-8")
    counter = {"n": 0}

    def repl(m):
        lat = float(m.group(1)); lon = float(m.group(2))
        glat, glon = wgs_to_gcj(lat, lon)
        counter["n"] += 1
        # 沿用原风格：3 位小数保持 3 位，4 位小数保持 4 位；统一升到 6 位更精确
        return f"latitude: {glat:.6f}, longitude: {glon:.6f}"

    new_text = PATTERN.sub(repl, text)
    SEED_PATH.write_text(new_text, encoding="utf-8")
    print(f"[seed] {counter['n']} pairs converted -> {SEED_PATH}")

if __name__ == "__main__":
    convert_csv()
    convert_seed()
