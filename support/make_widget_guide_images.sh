#!/bin/bash
#
# 生成「组件说明」页的三张配图（StepJoy/Assets.xcassets/WidgetGuide*.imageset）。
#
# 做法：Chrome headless 渲染 docs/prototype/widget-guide/*.html，
# 以 3 倍缩放输出 PNG（1170px 宽，对应 App 内 390pt 宽、@3x）。
# 中文与 emoji 走系统字体渲染，不依赖图像生成，保证不出错字。
#
# 用法：
#   bash support/make_widget_guide_images.sh
#
# 改插图：编辑 docs/prototype/widget-guide/*.html 后重跑本脚本。

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
ASSETS="$ROOT/StepJoy/Assets.xcassets"

if [ ! -x "$CHROME" ]; then
  echo "找不到 Chrome：$CHROME" >&2
  echo "没有 Chrome 时，可用任意无头浏览器按 390×400 / 390×360 / 390×300（3 倍）渲染同名 HTML。" >&2
  exit 1
fi

render() {
  local html="$1"
  local out="$2"
  local width="$3"
  local height="$4"
  "$CHROME" \
    --headless --disable-gpu --hide-scrollbars \
    --force-device-scale-factor=3 \
    --window-size="$width,$height" \
    --screenshot="$out" \
    "file://$html" >/dev/null 2>&1
  echo "已生成 $(basename "$out")"
}

render "$ROOT/docs/prototype/widget-guide/home.html" \
  "$ASSETS/WidgetGuideHome.imageset/WidgetGuideHome.png" 390 400

render "$ROOT/docs/prototype/widget-guide/lockscreen.html" \
  "$ASSETS/WidgetGuideLockScreen.imageset/WidgetGuideLockScreen.png" 390 360

render "$ROOT/docs/prototype/widget-guide/add.html" \
  "$ASSETS/WidgetGuideAdd.imageset/WidgetGuideAdd.png" 390 330
