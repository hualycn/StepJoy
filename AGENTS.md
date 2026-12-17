# 步里 StepJoy 项目指南

本文件适用于整个仓库。新会话开始时先阅读本文件，查看 `git status -sb`，再按任务查阅相关代码和文档。默认用中文沟通。保留用户已有改动，重构时保持业务规则，用户明确要求调整的部分除外。

## 每次变更都要同步维护

**工程发生变化时，必须在同一项任务中同步更新本文件，交付前核对，不能留到下次会话。**

- 修改功能、业务规则、目录、关键入口、数据模型、权限、版本、构建或测试流程时，直接改写下方对应内容。发现新的重要限制或容易复发的问题时，写明规避方法。
- 同步检查 [README](README.md)、[业务规则](docs/需求文档.md)、[数据模型](docs/数据模型.md) 和 [发布检查清单](docs/发布前检查清单.md)。涉及用户操作或隐私时，也要核对应用内帮助、[支持页](support/index.html)、[隐私政策](privacy-policy/index.html) 和 [用户手册生成脚本](软著材料/generate_manual.py)。
- 完成前对照实际改动逐项复核。若提交代码，将相关文档和本文件的更新一起提交。只保留当前有效信息，不追加会话流水账、临时路径或过期测试数字。纯格式等不影响本文件内容的变更，核对即可。

## 项目与入口

步里将 Apple 健康中的步行和跑步距离换算为虚拟线路进度。应用无账号、无自建后端，无需定位，只读取步数和步行加跑步距离，不写入或上传健康数据。

- 用 Xcode 打开 `StepJoy.xcodeproj`，方案为 `StepJoy`。当前版本 2.0.0，最低 iOS 17.6，Swift 5 语言模式，主应用默认使用 MainActor。版本和构建号由 [项目设置](StepJoy.xcodeproj/project.pbxproj) 统一管理。
- 主应用 `cn.hualy.app.StepJoy`，扩展 `cn.hualy.app.StepJoy.Widgets`，共享 App Group `group.cn.hualy.app.StepJoy`。签名和权限配置要保持一致，HealthKit 由主应用负责。
- [StepJoy/App](StepJoy/App) 中的 `StepJoyApp` 负责启动，`AppEnvironment` 和 `AppContainer` 装配依赖，`RootTabView` 管理首页、线路、伙伴三个标签页以及弹层和深链。
- [StepJoy/Coordination](StepJoy/Coordination) 的 `JourneySyncCoordinator` 通过 `SyncQueue` 串行处理引导、同步、切线和重置。[StepJoy/Core](StepJoy/Core) 提供健康查询、持久化、通知和诊断。
- [StepJoy/Features](StepJoy/Features) 按活动、首页、线路、伙伴、引导、设置组织业务。SwiftUI 视图负责展示和转发操作，计算与存储放在相应服务中。[StepJoy/Shared](StepJoy/Shared) 存放通用视图、主题和工具。
- [StepJoy/Widget](StepJoy/Widget) 写入汇总快照，[StepJoyWidgetShared](StepJoyWidgetShared) 共享格式、视图和时间线规则，[StepJoyWidget](StepJoyWidget) 提供 6 种组件。扩展只读取快照和偏好，不直接访问 SwiftData 或 HealthKit。

## 需要保持的行为

- 首次引导允许跳过授权、选线或选择伙伴，最后确认后才完成。今日活动和近七天趋势按本地自然日展示。没有可见样本时显示未知，不能据此断定用户拒绝了授权。只有步数时不推算用户里程。
- [SeedData.swift](StepJoy/Features/Journey/Models/SeedData.swift) 定义 21 条基础线路和 17 个可独立选择的章节。使用 WGS-84 坐标和米制里程。导入器按内容指纹更新，环线首尾可共用地点，图标和文案按路段保留。
- 运动按样本开始时间归属选线时段，含起点、不含终点。切换时刻属于新线路，晚到数据仍归原线路。未选线不累计。重置仅清除本线路的用户进度及历史计入时段，重建超越基准，保留伙伴位置、日记和其他线路。
- `HealthKitManager` 用锚点发现变化，`HealthSyncService` 按选线时段和 UTC 日查询系统汇总。步数与距离分别只增加超过已计入最高值的差额。向下修正不扣回进度。`SwiftDataProgressStore` 一次保存进度、区间汇总、两个锚点及同步时间，失败时回滚并保留重试能力。
- 伙伴每天本地时间 06:00 至 22:00 前进，每步 0.7 米。固定模式使用设定目标，影子模式使用昨天步数。切线冻结原线路，换形象继承位置，到终点停止。手动调位不补记运动、日记或超越。长线路使用连续滑块，在写入时按 100 米取整，避免为每一档创建视图。
- 八类本地提醒由 `NotificationScheduler` 管理。每次同步写入组件快照，刷新请求单独限频。跨天清除过期的今日数值，区分快照生成时间与健康数据读取时间。

## 存储与验证

- [AppDatabase.swift](StepJoy/Core/Persistence/AppDatabase.swift) 集中声明模型。2.0 使用私有的 `Application Support/StepJoy.store`，不读取、迁移或删除旧库。应用、预览和测试都要强引用 `ModelContainer`，直到相关模型和异步任务使用完毕，防止访问已失效的 SwiftData 对象导致进程退出。
- Debug 下用 `-uiTesting` 启动独立内存库和模拟健康数据。用 `-uiDebugScreen position -companionKm 250` 检查川藏线调位，用 `-uiDebugScreen widgetPreview` 检查组件布局。避免在用户的日常模拟器上重装或清空数据。
- 按改动范围验证。线路变化运行 `python3 -B support/validate_routes.py` 和导入测试。涉及存储或同步时重点检查 `SwiftDataProgressStoreTests` 与 `JourneySyncTests`，页面流程见 [StepJoyUITests](StepJoyUITests)。完整测试和 Release 无签名构建命令见 [README 的验证部分](README.md#验证)，持续集成配置见 [ios-build.yml](.github/workflows/ios-build.yml)。
- 交付时说明实际验证结果和未覆盖项。真实健康授权、手表后台投递、系统通知、桌面与锁屏刷新和签名归档需单独验证。
