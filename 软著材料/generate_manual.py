#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成步里StepJoy用户手册Word文档"""

from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn

def set_font(run, name_cn='宋体', name_en='Times New Roman', size=12, bold=False, color=None):
    run.font.name = name_en
    run._element.rPr.rFonts.set(qn('w:eastAsia'), name_cn)
    run.font.size = Pt(size)
    run.font.bold = bold
    if color:
        run.font.color.rgb = RGBColor(*color)

def add_title(doc, text):
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    run = p.add_run(text)
    set_font(run, '黑体', 'Times New Roman', 18, bold=True, color=(0, 0, 0))
    p.paragraph_format.space_after = Pt(18)
    return p

def add_heading1(doc, text):
    p = doc.add_paragraph()
    run = p.add_run(text)
    set_font(run, '黑体', 'Times New Roman', 16, bold=True, color=(0, 0, 0))
    p.paragraph_format.space_before = Pt(14)
    p.paragraph_format.space_after = Pt(6)
    p.paragraph_format.keep_with_next = True
    return p

def add_heading2(doc, text):
    p = doc.add_paragraph()
    run = p.add_run(text)
    set_font(run, '黑体', 'Times New Roman', 14, bold=True, color=(0, 0, 0))
    p.paragraph_format.space_before = Pt(11)
    p.paragraph_format.space_after = Pt(5)
    p.paragraph_format.keep_with_next = True
    return p

def add_heading3(doc, text):
    p = doc.add_paragraph()
    run = p.add_run(text)
    set_font(run, '黑体', 'Times New Roman', 12, bold=True, color=(0, 0, 0))
    p.paragraph_format.space_before = Pt(9)
    p.paragraph_format.space_after = Pt(4)
    p.paragraph_format.keep_with_next = True
    return p

def add_body(doc, text):
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
    p.paragraph_format.first_line_indent = Cm(0.74)
    p.paragraph_format.line_spacing = 1.5
    run = p.add_run(text)
    set_font(run, '宋体', 'Times New Roman', 12)
    return p

def add_list_item(doc, text):
    p = doc.add_paragraph()
    p.paragraph_format.left_indent = Cm(0.74)
    p.paragraph_format.line_spacing = 1.5
    run = p.add_run(text)
    set_font(run, '宋体', 'Times New Roman', 12)
    return p

def main():
    doc = Document()

    # 页面设置
    section = doc.sections[0]
    section.page_height = Cm(29.7)
    section.page_width = Cm(21)
    section.top_margin = Cm(2.5)
    section.bottom_margin = Cm(2.5)
    section.left_margin = Cm(2.5)
    section.right_margin = Cm(2.5)

    # 标题
    add_title(doc, '步里StepJoy软件用户手册')

    # 版本信息
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    run = p.add_run('版本：V1.0')
    set_font(run, '楷体', 'Times New Roman', 12)
    p.paragraph_format.space_after = Pt(24)

    # 第一章 软件概述
    add_heading1(doc, '一、软件概述')
    add_body(doc, '步里StepJoy是一款面向广大运动爱好者的健康运动类移动应用程序。软件通过记录用户每日步行步数、行走距离和消耗卡路里，结合趣味化的路线探索、图鉴收集、虚拟伙伴陪伴和运动排名等激励机制，帮助用户养成良好的运动习惯，提升健康水平。')
    add_body(doc, '软件集成苹果HealthKit健康数据框架，自动读取用户每日运动数据，无需手动输入。同时结合MapKit地图可视化技术，在地图上展示预设的运动路线和用户实时进度位置，让运动过程更加直观有趣。')
    add_body(doc, '本软件适用于iOS 12.0及以上系统的iPhone手机，全程无需联网即可使用核心功能，数据安全可靠。')

    # 第二章 运行环境
    add_heading1(doc, '二、运行环境')

    add_heading2(doc, '2.1 硬件环境')
    add_list_item(doc, 'iPhone手机，CPU主频1.5GHz及以上')
    add_list_item(doc, '运行内存2GB及以上')
    add_list_item(doc, '可用存储空间100MB及以上')
    add_list_item(doc, '支持GPS定位模块')

    add_heading2(doc, '2.2 软件环境')
    add_list_item(doc, '操作系统：iOS 12.0及以上版本')
    add_list_item(doc, '支持健康数据权限（HealthKit）')
    add_list_item(doc, '支持定位服务权限')

    # 第三章 安装与启动
    add_heading1(doc, '三、安装与启动')

    add_heading2(doc, '3.1 安装方式')
    add_body(doc, '用户可通过App Store搜索"步里StepJoy"进行下载安装。安装完成后，在手机桌面点击"步里StepJoy"图标即可启动软件。')

    add_heading2(doc, '3.2 首次启动')
    add_body(doc, '首次启动软件时，系统将弹出新手引导页面，引导用户完成以下设置：')
    add_list_item(doc, '（1）授权健康数据访问权限：软件需要读取用户的步数和行走距离数据，点击"允许"即可。')
    add_list_item(doc, '（2）授权定位服务权限：软件需要定位权限以在地图上展示运动路线，选择"使用App期间允许"。')
    add_list_item(doc, '（3）设置每日运动目标：用户可根据自身情况设定每日目标步数，默认推荐为6000步。')
    add_body(doc, '完成以上设置后，软件将自动进入主界面，首次启动时会自动内置多条城市运动路线数据，无需联网即可体验完整功能。')

    # 第四章 功能模块
    add_heading1(doc, '四、功能模块详细说明')

    add_heading2(doc, '4.1 首页与计步功能')
    add_body(doc, '首页是用户打开软件后看到的主界面，主要展示以下内容：')
    add_heading3(doc, '4.1.1 今日运动数据')
    add_body(doc, '页面中央以大号数字展示用户今日已走步数，下方同步显示今日行走距离和消耗卡路里。数据通过HealthKit实时读取，与系统健康App数据保持一致。')
    add_heading3(doc, '4.1.2 运动目标进度环')
    add_body(doc, '步数外围有一个环形进度条，直观展示用户今日运动目标的完成进度。当进度达到100%时，进度环变为高亮状态，并弹出庆祝动画提示用户达成目标。')
    add_heading3(doc, '4.1.3 当前路线卡片')
    add_body(doc, '首页下方展示用户当前选择的运动路线卡片，包括路线名称、总长度、已完成进度百分比。点击卡片可进入路线详情页面。')

    add_heading2(doc, '4.2 路线选择与进度追踪')
    add_heading3(doc, '4.2.1 路线列表')
    add_body(doc, '用户可在路线选择页面浏览软件内置的多条运动路线。每条路线均有不同的主题和长度，涵盖城市公园、滨河步道、环湖路线等多种场景。路线按难度分为简单、中等、困难三个等级，用户可根据自身体能选择合适的路线。')
    add_heading3(doc, '4.2.2 地图路线展示')
    add_body(doc, '选择路线后，软件在地图上完整展示该路线的全部节点和分段。已完成的路段显示为亮色，未完成的路段显示为灰色，用户可清晰看到自己的运动进度和接下来需要完成的路段。')
    add_heading3(doc, '4.2.3 实时进度计算')
    add_body(doc, '软件根据用户每日新增步数，自动计算在当前路线上的进度位置。当用户步数累计达到某个节点对应的距离时，自动解锁该节点，并弹出节点达成提示。')
    add_heading3(doc, '4.2.4 全屏地图浏览')
    add_body(doc, '点击地图可进入全屏模式，支持双指缩放、拖动查看完整路线。全屏模式下仍实时显示当前进度位置和已完成路段。')

    add_heading2(doc, '4.3 图鉴收集系统')
    add_heading3(doc, '4.3.1 图鉴页面')
    add_body(doc, '图鉴页面以卡片墙的形式展示所有可收集的路线图鉴。已收集解锁的路线图鉴显示彩色完整图案，未解锁的路线图鉴显示灰色剪影和名称提示。')
    add_heading3(doc, '4.3.2 图鉴解锁规则')
    add_body(doc, '当用户完成某条路线的全部节点（即走完该路线全程）时，自动解锁该路线对应的专属图鉴卡片。图鉴卡片包含路线名称、总长度、完成时间和专属纪念图案。')
    add_heading3(doc, '4.3.3 图鉴分类浏览')
    add_body(doc, '图鉴按主题分类，如城市公园系列、滨河步道系列、环湖路线系列等。用户可按分类筛选浏览已收集和待收集的图鉴，激发探索欲望，鼓励用户挑战更多路线。')

    add_heading2(doc, '4.4 虚拟小伙伴陪伴')
    add_heading3(doc, '4.4.1 伙伴陪伴展示')
    add_body(doc, '软件内置可爱的虚拟小伙伴角色，在用户运动过程中陪伴用户一同前进。小伙伴会出现在路线地图上，与用户同步前进，增加运动的趣味性。')
    add_heading3(doc, '4.4.2 伙伴成长体系')
    add_body(doc, '随着用户累计运动里程的增加，虚拟小伙伴也会不断成长进化。从初始形态逐步成长为更高阶形态，外观和特效都会随之变化，给用户带来持续的成长感和惊喜。')
    add_heading3(doc, '4.4.3 伙伴解锁')
    add_body(doc, '软件内置多种不同风格的虚拟小伙伴，用户通过完成特定的运动目标（如累计运动100公里、连续打卡30天等）可解锁更多小伙伴角色，自由选择喜欢的伙伴陪伴运动。')

    add_heading2(doc, '4.5 运动排名与成就系统')
    add_heading3(doc, '4.5.1 运动排名')
    add_body(doc, '排名页面展示用户在全平台用户中的运动排名，分为周排名和月排名两种维度。排名依据用户当期总步数进行排序，用户可查看自己的排名位置和与上一名的步数差距，激发竞争意识，鼓励坚持运动。')
    add_heading3(doc, '4.5.2 成就徽章')
    add_body(doc, '软件设置了丰富的成就徽章体系，涵盖多种运动场景：')
    add_list_item(doc, '· 初次运动：首次打开软件并记录步数')
    add_list_item(doc, '· 百步穿杨：单日步数达到10000步')
    add_list_item(doc, '· 持之以恒：连续打卡7天')
    add_list_item(doc, '· 路线新手：完成第一条运动路线')
    add_list_item(doc, '· 路线达人：累计完成5条运动路线')
    add_list_item(doc, '· 百公里：累计运动里程达到100公里')
    add_body(doc, '用户达成相应条件即可自动解锁成就徽章，已解锁的徽章在个人中心展示，未解锁的徽章显示解锁条件提示。')

    add_heading2(doc, '4.6 数据统计与个人中心')
    add_heading3(doc, '4.6.1 运动数据统计')
    add_body(doc, '软件按日、周、月三个维度展示用户运动数据统计，包括每日步数趋势图、每周步数对比、每月总里程等。通过直观的图表展示，帮助用户了解自身运动规律和进步情况。')
    add_heading3(doc, '4.6.2 个人中心')
    add_body(doc, '个人中心页面展示用户的核心数据总览：')
    add_list_item(doc, '· 累计运动天数')
    add_list_item(doc, '· 累计总步数')
    add_list_item(doc, '· 累计总里程')
    add_list_item(doc, '· 已完成路线数量')
    add_list_item(doc, '· 已收集图鉴数量')
    add_list_item(doc, '· 已解锁成就数量')
    add_body(doc, '用户可在此页面管理个人信息、查看已解锁的虚拟小伙伴和成就徽章。')

    # 第五章 常见问题
    add_heading1(doc, '五、常见问题')

    add_heading2(doc, '5.1 为什么步数和系统健康App不一致？')
    add_body(doc, '软件通过HealthKit框架读取系统健康数据，正常情况下数据应与系统健康App一致。如遇不一致，请检查：（1）是否已授权软件读取健康数据权限；（2）系统健康App中是否有手动添加的步数记录；（3）软件后台刷新是否被关闭。')

    add_heading2(doc, '5.2 为什么地图上不显示我的位置？')
    add_body(doc, '软件需要定位权限才能在地图上展示路线和位置。请检查：（1）是否已授权定位权限，建议选择"使用App期间允许"；（2）手机定位服务是否已开启；（3）是否在户外环境，室内GPS信号可能较弱。')

    add_heading2(doc, '5.3 运动数据会丢失吗？')
    add_body(doc, '所有运动数据均通过SwiftData框架保存在用户手机本地，不会上传至服务器，数据安全可靠。只要不删除软件，数据将一直保留。')

    add_heading2(doc, '5.4 可以同时进行多条路线吗？')
    add_body(doc, '同一时间只能选择一条运动路线进行挑战。用户可根据自身情况随时切换当前路线，已积累的进度数据会保留，切换回原路线时继续累计。')

    # 保存
    output_path = '/Users/sunhualei/projects/StepJoy/软著材料/步里StepJoy用户手册.docx'
    doc.save(output_path)
    print(f'用户手册已生成：{output_path}')

if __name__ == '__main__':
    main()
