#!/usr/bin/env python3
"""生成 App Store 功能展示图（1260 × 2736，iPhone 6.7"/6.9" 竖版）。

做法：水彩背景图 + 顶部品牌区（图标 / 步里 / 口号）+ 功能标题与说明 + 设备框内的真实截图。
中文文案用系统字体精确渲染，不使用图像生成，保证不出错字。

用法：
    python3 support/make_appstore_shots.py

换文案 / 换截图：改下面的 SHOTS 列表即可；同一张背景可复用，截图路径换成新的真机截图。
"""

from __future__ import annotations

import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

# ---------------------------------------------------------------- 基础配置

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BG_DIR = os.path.join(ROOT, "docs", "assets", "backgrounds")
OUT_DIR = os.path.join(ROOT, "docs", "assets", "appstore")
APP_ICON = os.path.join(ROOT, "StepJoy", "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png")

CANVAS = (1260, 2736)

# 字体：标题用宋体（衬线，和步里的品牌调性一致），正文用苹方（与 App 内 UI 一致）。
SERIF = "/System/Library/Fonts/Supplemental/Songti.ttc"
SERIF_BOLD = 1          # Songti SC Bold
SANS = "/System/Library/Fonts/Hiragino Sans GB.ttc"
SANS_MEDIUM = 2         # Hiragino Sans GB W6
SANS_REGULAR = 0        # Hiragino Sans GB W3

# 文字色比 App 内更重：营销图在浅色水彩上，颜色偏暖偏浅会整片"发灰"。
TITLE_COLOR = (36, 28, 23)
SUB_COLOR = (88, 72, 62)
SLOGAN_COLOR = (120, 99, 85)

# 设备框参数（按 iPhone 16 Pro 屏幕 1206×2622 的比例缩放）
SCREEN_W = 940
SCREEN_H = round(SCREEN_W * 2622 / 1206)
BEZEL = 15
SCREEN_RADIUS = round(SCREEN_W * 0.1368)
OUTER_RADIUS = SCREEN_RADIUS + BEZEL
PHONE_TOP = 578

# ---------------------------------------------------------------- 文案

SHOTS = [
    dict(
        out="AppStore-v5-01-首页.png",
        shot="/var/folders/kk/5rhdxlb50cb9br7qhr8m1mh00000gn/T/codex-clipboard-e995aebf-90e1-44d8-959b-0f0127c992cc.png",
        bg="bg-warm-01.png",
        title="每一步都算数",
        subtitle="读取「健康」里的步数与步行距离，实时换算成旅途上的里程",
    ),
    dict(
        out="AppStore-v5-02-线路.png",
        shot="/var/folders/kk/5rhdxlb50cb9br7qhr8m1mh00000gn/T/codex-clipboard-cee7a593-9d46-40cd-8a51-6f9cfeeb57b6.png",
        bg="bg-03-new.png",
        title="真实线路，一站一站点亮",
        subtitle="把每天的里程铺在真实地图上，走到哪个节点就点亮哪个",
    ),
    dict(
        out="AppStore-v5-03-选线路.png",
        shot="/var/folders/kk/5rhdxlb50cb9br7qhr8m1mh00000gn/T/codex-clipboard-aa1ed7ea-ae7f-4128-a023-da5ad1d4aab2.png",
        bg="bg-01.png",
        title="长城、漓江、318，挑一条出发",
        subtitle="轻松 / 适中 / 挑战三档难度，每条线路的进度独立保存",
    ),
    dict(
        out="AppStore-v5-04-伙伴.png",
        shot="/var/folders/kk/5rhdxlb50cb9br7qhr8m1mh00000gn/T/codex-clipboard-e4498b7f-e8bc-40e8-a931-3eb3720c32eb.png",
        bg="bg-02-soft.png",
        title="有个伙伴，路上不孤单",
        subtitle="它按固定节奏或你昨天的步数前进，超越与被超越都记进旅行日记",
    ),
    dict(
        out="AppStore-v5-05-功能说明.png",
        shot="/var/folders/kk/5rhdxlb50cb9br7qhr8m1mh00000gn/T/codex-clipboard-29f84344-35cd-46fd-aa07-587fcfd42fa0.png",
        bg="bg-warm-03.png",
        title="一个 App，装下整段旅程",
        subtitle="步数记录 · 云旅行线路 · 线路节点 · 多条线路 · 同行伙伴 · 旅行日记",
    ),
]

# ---------------------------------------------------------------- 文字工具


def fit_font(path: str, index: int, text: str, target_w: float, size: int, min_size: int = 40):
    """按目标宽度自动收字号，避免标题超出版心。"""
    probe = ImageDraw.Draw(Image.new("RGB", (10, 10)))
    while size > min_size:
        font = ImageFont.truetype(path, size, index=index)
        if probe.textlength(text, font=font) <= target_w:
            return font
        size -= 2
    return ImageFont.truetype(path, min_size, index=index)


def fit_single_line(path: str, index: int, text: str, target_w: float,
                    size: int, min_size: int):
    """尽量把一行文字塞进版心，塞不下才交给调用方折行。"""
    probe = ImageDraw.Draw(Image.new("RGB", (10, 10)))
    while size > min_size:
        font = ImageFont.truetype(path, size, index=index)
        if probe.textlength(text, font=font) <= target_w:
            return font, True
        size -= 1
    font = ImageFont.truetype(path, min_size, index=index)
    return font, probe.textlength(text, font=font) <= target_w


def wrap_cjk(text: str, font, max_w: float) -> list[str]:
    """按字符折行（中文没有空格，不能用按词折行）。"""
    probe = ImageDraw.Draw(Image.new("RGB", (10, 10)))
    lines, cur = [], ""
    for ch in text:
        if probe.textlength(cur + ch, font=font) <= max_w or not cur:
            cur += ch
        else:
            lines.append(cur)
            cur = ch
    if cur:
        lines.append(cur)
    return lines


def draw_tracked(draw: ImageDraw.ImageDraw, center_x: float, center_y: float,
                 text: str, font, fill, tracking: float = 0) -> None:
    """带字距的居中文字（口号需要拉开字距才好看）。"""
    widths = [draw.textlength(ch, font=font) for ch in text]
    total = sum(widths) + tracking * (len(text) - 1)
    x = center_x - total / 2
    for ch, w in zip(text, widths):
        draw.text((x, center_y), ch, font=font, fill=fill, anchor="lm")
        x += w + tracking


# ---------------------------------------------------------------- 素材处理


def prepare_screenshot(path: str) -> Image.Image:
    """把截图顶部的状态栏时间换成 9:41（营销图惯例），其余像素原样保留。"""
    shot = Image.open(path).convert("RGB")
    draw = ImageDraw.Draw(shot)

    # 状态栏底色与 App 顶部背景同色，直接取样填充，改完不会留下色块接缝。
    bg = shot.getpixel((30, 30))
    draw.rectangle([120, 30, 400, 165], fill=bg)

    time_font = ImageFont.truetype(SANS, 62, index=SANS_MEDIUM)
    # 时间在系统状态栏里是左栏居中的，位置沿用原截图的视觉重心。
    draw.text((252, 96), "9:41", font=time_font, fill=(10, 10, 10), anchor="mm")
    return shot


def rounded_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, size[0] - 1, size[1] - 1], radius=radius, fill=255
    )
    return mask


def build_phone(shot: Image.Image) -> Image.Image:
    """画出设备边框并把截图装进去，返回带透明通道的手机图层。"""
    outer = (SCREEN_W + BEZEL * 2, SCREEN_H + BEZEL * 2)
    phone = Image.new("RGBA", outer, (0, 0, 0, 0))

    # 中框：近黑底 + 极轻的竖向渐变，避免浅灰中框显得像旧机型。
    grad = Image.new("RGB", (1, outer[1]))
    for y in range(outer[1]):
        t = y / max(outer[1] - 1, 1)
        grad.putpixel((0, y), (
            round(58 - 34 * t),
            round(57 - 34 * t),
            round(61 - 34 * t),
        ))
    frame = grad.resize(outer).convert("RGBA")
    frame.putalpha(rounded_mask(outer, OUTER_RADIUS))
    phone.alpha_composite(frame)

    # 内圈高光：一条细亮线，用来区分中框与屏幕，也是真机的观感来源。
    ImageDraw.Draw(phone).rounded_rectangle(
        [BEZEL - 2, BEZEL - 2, BEZEL + SCREEN_W + 1, BEZEL + SCREEN_H + 1],
        radius=SCREEN_RADIUS + 2, outline=(255, 255, 255, 70), width=2,
    )
    # 外圈暗边：压在浅色背景上时，给设备一个清晰的轮廓。
    ImageDraw.Draw(phone).rounded_rectangle(
        [1, 1, outer[0] - 2, outer[1] - 2],
        radius=OUTER_RADIUS - 1, outline=(40, 36, 34, 90), width=2,
    )

    # 屏幕：圆角裁切后贴入，四周留出 BEZEL 宽的边框。
    screen = shot.resize((SCREEN_W, SCREEN_H), Image.LANCZOS).convert("RGBA")
    screen.putalpha(rounded_mask((SCREEN_W, SCREEN_H), SCREEN_RADIUS))
    phone.alpha_composite(screen, (BEZEL, BEZEL))

    draw = ImageDraw.Draw(phone)
    # 灵动岛：截图本身不含它（系统截图会略过），这里补上。
    island_w, island_h = round(SCREEN_W * 0.3085), round(SCREEN_W * 0.0896)
    island_x = BEZEL + (SCREEN_W - island_w) // 2
    island_y = BEZEL + round(SCREEN_W * 0.028)
    draw.rounded_rectangle(
        [island_x, island_y, island_x + island_w, island_y + island_h],
        radius=island_h // 2, fill=(12, 12, 14, 255),
    )
    # 前摄：极暗的小圆点，太亮会显得廉价。
    cam_r = round(island_h * 0.22)
    cam_cx = island_x + island_w - round(island_h * 0.42)
    cam_cy = island_y + island_h // 2
    draw.ellipse([cam_cx - cam_r, cam_cy - cam_r, cam_cx + cam_r, cam_cy + cam_r],
                 fill=(30, 32, 40, 255))

    # 侧键：贴在中框外缘，让设备看起来更真实。
    for (x, y0, y1) in [
        (0, round(outer[1] * 0.20), round(outer[1] * 0.27)),
        (0, round(outer[1] * 0.30), round(outer[1] * 0.39)),
    ]:
        draw.rounded_rectangle([x - 5, y0, x + 5, y1], radius=5, fill=(78, 76, 80, 255))
    for (x, y0, y1) in [
        (outer[0], round(outer[1] * 0.24), round(outer[1] * 0.36)),
    ]:
        draw.rounded_rectangle([x - 5, y0, x + 5, y1], radius=5, fill=(78, 76, 80, 255))
    return phone


def add_top_veil(canvas: Image.Image) -> None:
    """顶部加一层极淡的白雾：既压住背景细节，也保证深色文字始终清晰。"""
    h = 900
    veil = Image.new("L", (1, h))
    for y in range(h):
        falloff = 1 - y / (h - 1)
        veil.putpixel((0, y), round(205 * falloff ** 1.5))
    veil = veil.resize((CANVAS[0], h))
    canvas.alpha_composite(Image.merge("RGBA", (
        Image.new("L", (CANVAS[0], h), 255),
        Image.new("L", (CANVAS[0], h), 253),
        Image.new("L", (CANVAS[0], h), 250),
        veil,
    )), (0, 0))


# ---------------------------------------------------------------- 合成单张


def compose(spec: dict) -> str:
    canvas = Image.open(os.path.join(BG_DIR, spec["bg"])).convert("RGB").resize(CANVAS)
    canvas = canvas.convert("RGBA")
    add_top_veil(canvas)

    draw = ImageDraw.Draw(canvas)
    cx = CANVAS[0] / 2

    # 品牌区：真实 App 图标 + 名称 + 口号
    # 图标给足尺寸：图标内部自带「步里」二字，太小会糊成一团、和右侧字体打架。
    icon_size = 104
    icon = Image.open(APP_ICON).convert("RGBA").resize((icon_size, icon_size), Image.LANCZOS)
    icon.putalpha(rounded_mask((icon_size, icon_size), round(icon_size * 0.24)))
    name_font = ImageFont.truetype(SERIF, 58, index=SERIF_BOLD)
    name_w = draw.textlength("步里", font=name_font)
    brand_gap = 24
    brand_w = icon_size + brand_gap + name_w
    brand_x = cx - brand_w / 2
    icon_top = 118
    canvas.alpha_composite(icon, (round(brand_x), icon_top))
    draw.text((brand_x + icon_size + brand_gap, icon_top + icon_size / 2),
              "步里", font=name_font, fill=TITLE_COLOR, anchor="lm")

    slogan_font = ImageFont.truetype(SANS, 34, index=SANS_MEDIUM)
    draw_tracked(draw, cx, 262, "步里之间，自有远方", slogan_font, SLOGAN_COLOR, tracking=7)

    # 功能标题 + 说明
    title_font = fit_font(SERIF, SERIF_BOLD, spec["title"], target_w=1060, size=92, min_size=60)
    draw.text((cx, 366), spec["title"], font=title_font, fill=TITLE_COLOR, anchor="mm")

    # 说明文字优先压成一行：折行会明显拉低标题区的整洁度。
    # 用 W6（中黑）而不是 W3：浅色背景上细字重会被水彩吃掉。
    sub_font, single_line = fit_single_line(SANS, SANS_MEDIUM, spec["subtitle"],
                                            target_w=1104, size=40, min_size=31)
    lines = [spec["subtitle"]] if single_line else wrap_cjk(spec["subtitle"], sub_font, max_w=1020)
    line_h = 54
    start_y = 474 if len(lines) == 1 else 474 - line_h / 2
    for i, line in enumerate(lines[:2]):
        draw.text((cx, start_y + i * line_h), line, font=sub_font, fill=SUB_COLOR, anchor="mm")

    # 设备框 + 投影
    phone = build_phone(prepare_screenshot(spec["shot"]))
    px = round(cx - phone.width / 2)
    shadow = Image.new("RGBA", CANVAS, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        [px + 10, PHONE_TOP + 26, px + phone.width - 10, PHONE_TOP + phone.height + 14],
        radius=OUTER_RADIUS, fill=(74, 52, 40, 96),
    )
    canvas.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(26)))
    canvas.alpha_composite(phone, (px, PHONE_TOP))

    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, spec["out"])
    canvas.convert("RGB").save(out_path, optimize=True)
    return out_path


def main() -> int:
    for spec in SHOTS:
        if not os.path.exists(spec["shot"]):
            print(f"缺少截图：{spec['shot']}", file=sys.stderr)
            return 1
        print("生成", compose(spec))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
