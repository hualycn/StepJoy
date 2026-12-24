#!/usr/bin/env python3
"""用 python-docx 生成本版本的步里用户手册。"""

import argparse
import re
from pathlib import Path

from docx import Document
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor

DIRECTORY = Path(__file__).resolve().parent
PROJECT = DIRECTORY.parent / "StepJoy.xcodeproj" / "project.pbxproj"


def setting(key):
    values = set(re.findall(rf"^\s*{key}\s*=\s*([\d.]+);", PROJECT.read_text(encoding="utf-8"), re.M))
    if len(values) != 1:
        raise ValueError(f"请核对项目中 {key} 的配置")
    return values.pop()


def paragraph(doc, text, style="Normal"):
    p = doc.add_paragraph(style=style)
    run = p.add_run(text)
    heading = style != "Normal"
    run.font.name = "Times New Roman"
    run._element.rPr.rFonts.set(qn("w:eastAsia"), "Hiragino Sans GB" if heading else "Songti SC")
    run.font.size = Pt({"Title": 20, "Heading 1": 16, "Heading 2": 14}.get(style, 12))
    run.font.bold = heading
    run.font.color.rgb = RGBColor(0, 0, 0)
    p.paragraph_format.keep_with_next = heading
    p.paragraph_format.line_spacing = Pt({"Title": 34, "Heading 1": 27, "Heading 2": 22}.get(style, 19))
    p.paragraph_format.space_before = Pt(8 if heading else 0)
    p.paragraph_format.space_after = Pt(5)
    if style == "Title":
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    elif not heading:
        p.paragraph_format.first_line_indent = Cm(0.74)


def generate(path):
    version = setting("MARKETING_VERSION")
    system = setting("IPHONEOS_DEPLOYMENT_TARGET")
    doc = Document()
    doc.core_properties.title = f"步里 StepJoy {version} 用户手册"
    section = doc.sections[0]
    section.page_height, section.page_width = Cm(29.7), Cm(21)
    section.top_margin = section.bottom_margin = Cm(2.5)
    section.left_margin = section.right_margin = Cm(2.5)

    paragraph(doc, doc.core_properties.title, "Title")
    paragraph(doc, "一、开始使用", "Heading 1")
    paragraph(doc, f"请在安装了 iOS {system} 或更高版本的 iPhone 上打开步里。步里根据你日常步行和跑步的距离，在选定线路上标出虚拟位置。无需注册，也无需开启定位。")
    paragraph(doc, "在欢迎页点“开始”。如需同步运动数据，点“授权并继续”，允许步里读取 Apple 健康中的步数与步行和跑步距离。也可以点“暂不授权，先看看”，稍后在首页授权。")
    paragraph(doc, "选择一条线路和一位同行伙伴。这两步都可以跳过。在最后一页确认选择，进入首页。")

    paragraph(doc, "在 iPhone Duo 上，标签和菜单按钮有时会显示在屏幕侧边。展开后可并排查看旅程和今日活动。半折时可在折痕两边分别滚动。")

    paragraph(doc, "二、查看进度", "Heading 1")
    paragraph(doc, "2.1 今日活动和近七天趋势", "Heading 2")
    paragraph(doc, "在首页查看今日步数、距离和目标进度。消耗的热量和活动时长根据步数估算。近七天图表支持切换步数与距离。轻点首页的步数目标即可调整，默认目标为每天 6,000 步。")
    paragraph(doc, "如只调整今天的目标，展开“晨间旅行计划”，选择轻松、日常或挑战，次日自动恢复常规目标。")
    paragraph(doc, "2.2 选线与切换", "Heading 2")
    paragraph(doc, "点“线路”标签。首次选线时点“选择线路”。已有线路时，点顶部卡片的“切换线路”，走到终点后点“开启新旅程”。也可从首页打开线路库。")
    paragraph(doc, "按名称、节点或难度查找线路。长线路还可以按章节体验。选定后，顶部卡片显示起终点、整体进度、已走距离和预计完成时间。在本页还可以查看线路地图、当前路段和节点时间线。")
    paragraph(doc, "每条线路和章节各自保存进度。切换后，之前线路的进度保留。运动按开始时选中的线路累计。未选线时，运动只反映在日常活动中。")
    paragraph(doc, "2.3 重新出发", "Heading 2")
    paragraph(doc, "点首页导航栏的三点按钮打开菜单，进入“设置”，选择“重置当前线路进度”。确认后，你在这条线路上的累计步数和距离清零。其他线路的进度、伙伴位置、旅行日记和手账保留。")
    paragraph(doc, "2.4 沿途风景和旅行手账", "Heading 2")
    paragraph(doc, "选线后，点首页的风景图，切换晨光、白昼、日落或星夜。手机会提前绘制沿途插画，离线也能查看。风景详情会随场景显示云朵、水波和星光。")
    paragraph(doc, "点“手账”标签。当天有新距离记入线路时会收到一张明信片，同一天换线也只收一张。点开查看各线路的里程，达到步数目标后还能获得邮戳。")
    paragraph(doc, "点“旅行护照”查看地点章、完赛章、里程章及特殊成就章。点开印章或明信片，轻点导航栏的爱心，即可在“收藏”中找到它。")
    paragraph(doc, "在明信片详情点“保存到相册”，允许步里添加照片。图片含虚拟地点、日期和时段，不含运动指标。步里不会读取你的照片。")
    paragraph(doc, "2.5 挑战、故事与报告", "Heading 2")
    paragraph(doc, "在手账顶部点“周挑战”。完成两项可获得周章，全部完成加金星。点“沿途故事”作出选择，之后可回看结局。")
    paragraph(doc, "点“足迹地图”查看虚拟线路进度，点地图或地点名查看沿途地点。点“旅行报告”切换月报或年报，可选择其他有记录的月份或年份。")

    doc.add_page_break()
    paragraph(doc, "三、与伙伴同行", "Heading 1")
    paragraph(doc, "打开“伙伴”页，点“选择伙伴”。固定节奏按设定的每日步数前进，影子模式以你昨天的步数为目标。伙伴每天在 06:00 至 22:00 之间前进，到达终点后停下。")
    paragraph(doc, "点“更换”可以修改形象或强度，已走的进度保留。选择线路后，可以点“调整伙伴位置”，回到起点、与你平齐、前进到下一站，或拖动滑块并用加减按钮按 100 米微调。点“确认调整”保存。")
    paragraph(doc, "点头像摸摸头，或点“打招呼”。每天首次互动、同行前进、同行日达标和完成周挑战会增加亲密度。点“换装”挑选装扮，点“来信”查看伙伴写给你的信。阿步和团团共享等级，各自保留穿搭和信件。")
    paragraph(doc, "点“旅行日记”查看节点和超越记录。手动调位不会触发超越提醒，也不会补写日记。")

    paragraph(doc, "四、提醒和小组件", "Heading 1")
    paragraph(doc, "在“设置”中按需开启每日提醒、伙伴动态和运动提醒。若未收到提醒，请检查系统是否允许步里发送通知。")
    paragraph(doc, "长按主屏幕空白处，进入编辑模式并添加步里小组件。可选择今日步数、在路上、伙伴差距、下一站、近 7 天或换条线路走。在菜单的“组件说明”中可以隐藏锁屏上的具体步数。")

    paragraph(doc, "五、常见问题", "Heading 1")
    paragraph(doc, "5.1 为什么有步数，线路却没有前进？", "Heading 2")
    paragraph(doc, "请确认已选线，并在健康权限中允许读取步行和跑步距离。步里按距离推进线路。今日活动可能包含选线前的运动，所以和线路累计值会有差别。")
    paragraph(doc, "5.2 为什么组件还没更新？", "Heading 2")
    paragraph(doc, "可以先在首页下拉刷新。手表同步、健康数据后台投递和桌面组件刷新都由系统调度，可能会有延迟。")
    paragraph(doc, "5.3 数据保存在什么地方？", "Heading 2")
    paragraph(doc, "步里将线路进度、活动汇总、伙伴、日记、手账和插画保存在本机。它只读取健康数据，不会向 Apple 健康写入数据，也不提供账号或跨设备同步。已保存到相册的明信片由系统管理，删除步里后仍会保留。")
    doc.save(path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", nargs="?", type=Path, default=DIRECTORY / "步里StepJoy用户手册.docx")
    args = parser.parse_args()
    generate(args.output)
    print(args.output)
