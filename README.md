# 步里 StepJoy

[查看 2.1.0 更新说明和升级注意事项](docs/2.1.0更新说明.md)

步里把 Apple 健康中的步行和跑步距离换算成虚拟线路的进度。应用内有 21 条基础线路、17 个可单独选择的章节、同行伙伴、旅行手账和 6 种小组件。无需登录，也不需要定位权限。

点首页导航栏的三点按钮即可打开菜单，进入「设置」「我的旅程」或「使用帮助」。普通 iPhone 滑到「近 7 天」时，顶部仍显示「首页」和三点按钮。

iPhone Duo 保留首页、线路、伙伴、手账四个标签。外屏上系统可能把标签和三点按钮放到侧边。展开后，宽度足够时可并排看旅程和今日活动、线路地图和节点时间线。半折时内容沿折痕左右或上下排列，可分别滚动。

在「线路」页顶部查看当前线路、起终点和整体进度。点卡片上的「切换线路」可以换一条线路或单独走一章。抵达终点后，按钮显示「开启新旅程」。每条线路和每个章节分别保存进度。

## 本地运行

用 Xcode 27.1 或更新版本打开 `StepJoy.xcodeproj`，选择 `StepJoy` 方案和 iPhone 模拟器。项目最低支持 iOS 17.6，使用 SwiftUI、SwiftData、HealthKit 和 WidgetKit。主应用与扩展从项目设置继承版本号。

- 正常启动使用本机数据库。手账沿用 `Application Support/StepJoy.store`，在 2.0 数据库中增加手账记录并保留进度。更早的独立旧库保持原样。
- Debug 下使用 `-uiTesting` 可以从空白状态体验引导，使用模拟健康数据和内存数据库，不会请求健康与通知权限。
- Debug 下使用 `-uiDebugScreen home` 直接进入示例页面。还可以选择 `route`、`position`、`picker`、`journal`、`settings`、`widgets` 或 `widgetPreview`。可加 `-companionKm 800` 指定伙伴位置。
- 使用 `-uiDebugScreen route -routeKm 697` 模拟在川藏线上已走 697 公里，改为 `-routeKm 2140` 查看完赛状态。
- 真机运行需要为应用和扩展配置签名及同一个 App Group。应用还需要 HealthKit 读取和后台投递能力。

## 旅行手账与离线绘图

- 首页的晨间旅行计划可单独调整当天目标。点风景图可切换晨光、白昼、日落和星夜，详情按场景叠加云朵、水波或星光。
- 伙伴页可以摸头、打招呼、换装和读信。阿步和团团共享亲密等级，各自保留穿搭与来信。Debug 用 `-uiDebugScreen friend` 查看。
- 当天有新增线路里程可收一张明信片。在「手账」查看周挑战、沿途故事、足迹地图、月报和年报。旅行护照保留地点章、完赛章、里程章与特殊成就章。Debug 用 `-uiDebugScreen journal` 直接查看模拟行程。
- 明信片详情只提供「保存到相册」，点击时请求仅添加照片的权限。保存的原图包含虚拟地点、日期和时段，不包含活动数据。已存入相册的副本由系统管理。

[绘图表](StepJoy/Shared/Artwork/TravelPlaces.json) 为 253 个地点提供场景、主图案、环境和装饰信息。设备空闲时按当前站和后两站预绘，无需网络、模型或额外权限。SwiftUI 展示已准备的图片，绘制、文件读写和解码在独立的 `ArtworkFiles` 中串行完成。详见 [2.1 执行计划](docs/2.1执行计划.md)。

## 目录

| 路径 | 主要职责 |
| --- | --- |
| [StepJoy/App](StepJoy/App) | 创建应用依赖，管理标签页、弹层和深链 |
| [StepJoy/Coordination](StepJoy/Coordination) | 串行处理引导、同步、选线与重置，更新伙伴、提醒和组件 |
| [StepJoy/Core](StepJoy/Core) | HealthKit、持久化、通知与启动诊断 |
| [StepJoy/Features](StepJoy/Features) | 首页、活动、线路、伙伴、手账、引导、设置的界面与业务规则 |
| [StepJoy/Shared](StepJoy/Shared) | 离线绘图与图片缓存、主题、通用视图与工具 |
| [StepJoy/Widget](StepJoy/Widget) | 主应用生成并写入组件快照 |
| [StepJoyWidgetShared](StepJoyWidgetShared) | 两个目标共用的快照、格式、视图和时间线规则 |
| [StepJoyWidget](StepJoyWidget) | 六种组件、时间线提供者和指标切换操作 |
| [StepJoyTests](StepJoyTests) 与 [StepJoyUITests](StepJoyUITests) | 模型和业务回归测试、界面流程与启动性能测试 |

## 验证

运行以下命令校验线路并执行测试。将示例设备名换成本机已安装的模拟器即可。

```sh
python3 -B support/validate_routes.py
xcodebuild test -project StepJoy.xcodeproj -scheme StepJoy \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -parallel-testing-enabled NO
xcodebuild build -project StepJoy.xcodeproj -scheme StepJoy \
  -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO
```

[自适应布局](StepJoy/Shared/Components/AdaptivePage.swift) 以容器尺寸为准。iOS 17.6 保留单栏，iOS 27.1 起可读取系统提供的折痕区域。`PageMetricsTests` 检查栏宽、辅助字号和折痕避让。[持续集成](.github/workflows/ios-build.yml) 在 iPhone 17 上运行完整测试，在 Duo 上验证系统栏与章节切换。用 Device Hub 切换 Duo 的 Closed、Partially Open 和 Open，并在各个姿态下旋转，逐项核对[发布检查清单](docs/发布前检查清单.md)。

线路定义在 [SeedData.swift](StepJoy/Features/Journey/Models/SeedData.swift)，使用 WGS-84 坐标和米制里程。节点变更要同步核对绘图表，并运行校验脚本和导入测试。`ArtworkTests` 覆盖全部地点的四个时段与印章、调度及缓存，`TravelJournalTests` 验证升级、补章、跨日和失败回滚。`TravelLifeTests` 覆盖目标恢复、亲密度、挑战、迟到数据、地图、报告、故事及保存原图。导入器根据内容指纹判断是否更新。需要核对坐标时，可运行 `python3 -B support/validate_routes.py --csv /tmp/stepjoy-routes.csv` 从当前定义导出基础线路节点。

[用户手册生成脚本](软著材料/generate_manual.py) 从项目设置读取版本和最低系统要求。安装 Python 依赖 `python-docx` 后，运行 `python3 -B 软著材料/generate_manual.py /tmp/StepJoy.docx` 生成文档。

开发和发布前请查阅[业务规则](docs/需求文档.md)、[数据模型](docs/数据模型.md)和[发布检查清单](docs/发布前检查清单.md)。[支持页](support/index.html)和[隐私政策](privacy-policy/index.html)是待发布的静态页面源码。
