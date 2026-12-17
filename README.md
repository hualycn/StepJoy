# 步里 StepJoy

步里把 Apple 健康中的步行和跑步距离换算成虚拟线路的进度。应用内有 21 条基础线路、17 个可单独选择的章节、同行伙伴和 6 种小组件。无需登录，也不需要定位权限。

## 本地运行

用 Xcode 打开 `StepJoy.xcodeproj`，选择 `StepJoy` 方案和 iPhone 模拟器。项目最低支持 iOS 17.6，使用 SwiftUI、SwiftData、HealthKit 和 WidgetKit。主应用与扩展从项目设置继承版本号。

- 正常启动使用本机数据库。2.0 使用新的 `Application Support/StepJoy.store`，首次启动重新引导。应用不读取或删除其他版本的数据库。
- Debug 下使用 `-uiTesting` 可以从空白状态体验引导，使用模拟健康数据和内存数据库，不会请求健康与通知权限。
- Debug 下使用 `-uiDebugScreen home` 直接进入示例页面。还可以选择 `route`、`position`、`picker`、`settings`、`widgets` 或 `widgetPreview`。可加 `-companionKm 800` 指定伙伴位置。
- 真机运行需要为应用和扩展配置签名及同一个 App Group。应用还需要 HealthKit 读取和后台投递能力。

## 目录

| 路径 | 主要职责 |
| --- | --- |
| [StepJoy/App](StepJoy/App) | 创建应用依赖，管理标签页、弹层和深链 |
| [StepJoy/Coordination](StepJoy/Coordination) | 串行处理引导、同步、选线与重置，更新伙伴、提醒和组件 |
| [StepJoy/Core](StepJoy/Core) | HealthKit、持久化、通知与启动诊断 |
| [StepJoy/Features](StepJoy/Features) | 首页、活动、线路、伙伴、引导、设置的界面与业务规则 |
| [StepJoy/Shared](StepJoy/Shared) | 主题、通用视图与工具 |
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

线路定义在 [SeedData.swift](StepJoy/Features/Journey/Models/SeedData.swift)，使用 WGS-84 坐标和米制里程。修改后运行校验脚本和导入测试。导入器根据内容指纹判断是否更新。需要核对坐标时，可运行 `python3 -B support/validate_routes.py --csv /tmp/stepjoy-routes.csv` 从当前定义导出基础线路节点。

[用户手册生成脚本](软著材料/generate_manual.py) 从项目设置读取版本和最低系统要求。安装 Python 依赖 `python-docx` 后，运行 `python3 -B 软著材料/generate_manual.py /tmp/StepJoy.docx` 生成文档。

开发和发布前请查阅[业务规则](docs/需求文档.md)、[数据模型](docs/数据模型.md)和[发布检查清单](docs/发布前检查清单.md)。[支持页](support/index.html)和[隐私政策](privacy-policy/index.html)是待发布的静态页面源码。
