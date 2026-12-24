# 步里 StepJoy 项目指南

本文件适用于整个仓库。新会话开始时先阅读本文件，查看 `git status -sb`，再按任务查阅相关代码和文档。默认用中文沟通。保留用户已有改动，重构时保持业务规则，用户明确要求调整的部分除外。

## 每次变更都要同步维护

**工程发生变化时，必须在同一项任务中同步更新本文件，交付前核对，不能留到下次会话。**

- 修改功能、业务规则、目录、关键入口、数据模型、权限、版本、构建或测试流程时，直接改写下方对应内容。发现新的重要限制或容易复发的问题时，写明规避方法。
- 同步检查 [README](README.md)、[业务规则](docs/需求文档.md)、[数据模型](docs/数据模型.md) 和 [发布检查清单](docs/发布前检查清单.md)。涉及用户操作或隐私时，也要核对应用内帮助、[支持页](support/index.html)、[隐私政策](privacy-policy/index.html) 和 [用户手册生成脚本](软著材料/generate_manual.py)。
- 完成前对照实际改动逐项复核。若提交代码，将相关文档和本文件的更新一起提交。只保留当前有效信息，不追加会话流水账、临时路径或过期测试数字。纯格式等不影响本文件内容的变更，核对即可。

## 项目与入口

步里将 Apple 健康中的步行和跑步距离换算为虚拟线路进度。应用无账号、无自建后端，无需定位，只读取步数和步行加跑步距离，不写入或上传健康数据。仅在用户点击「保存到相册」时使用 Photos 的 `.addOnly` 和 `NSPhotoLibraryAddUsageDescription`，保存不含运动指标的明信片原图。禁止读取照片或自动导出。

- 用 Xcode 27.1 或更新版本打开 `StepJoy.xcodeproj`，方案为 `StepJoy`。当前版本 2.1.0，最低 iOS 17.6，Swift 5 语言模式，主应用默认使用 MainActor。版本和构建号由 [项目设置](StepJoy.xcodeproj/project.pbxproj) 统一管理。
- 主应用 `cn.hualy.app.StepJoy`，扩展 `cn.hualy.app.StepJoy.Widgets`，共享 App Group `group.cn.hualy.app.StepJoy`。签名和权限配置要保持一致，HealthKit 由主应用负责。
- 主应用的 [隐私清单](StepJoy/PrivacyInfo.xcprivacy) 用 `C617.1` 声明按文件修改时间清理应用内预览缓存。应用与扩展各自声明所用的 UserDefaults 用途。
- [2.1.0 更新说明](docs/2.1.0更新说明.md) 面向用户，区分从 2.0 和 1.x 升级时的数据保留范围。[商店文案](docs/AppStore推广文案.md) 包含 App Store 短版更新说明和审核备注。商店的[隐私政策](https://hualycn.github.io/CloudTrek/privacy.html)和[技术支持](https://hualycn.github.io/CloudTrek/techSupport.html)由独立的 `hualycn/CloudTrek` 仓库发布，分别对应根目录的 `privacy.html` 和 `techSupport.html`。更新后核对两个线上文件与本地页面内容一致。
- [StepJoy/App](StepJoy/App) 中的 `StepJoyApp` 负责启动，`AppEnvironment` 和 `AppContainer` 装配依赖，`RootTabView` 管理首页、线路、伙伴、手账四个标签页以及弹层和深链。手账入口为 `stepjoy://journal`。
- [StepJoy/Coordination](StepJoy/Coordination) 的 `JourneySyncCoordinator` 通过 `SyncQueue` 串行处理引导、同步、切线和重置。[StepJoy/Core](StepJoy/Core) 提供健康查询、持久化、通知和诊断。
- [StepJoy/Features](StepJoy/Features) 按活动、首页、线路、伙伴、手账、引导、设置组织业务。[Journal](StepJoy/Features/Journal) 负责旅行手账、每周挑战、沿途故事、足迹地图、报告和相册保存。`CompanionFriendship` 提供伙伴互动、换装和信箱，`MorningPlanCard` 提供当日目标。SwiftUI 视图负责展示和转发操作，计算与存储放在相应服务中。[StepJoy/Shared](StepJoy/Shared) 存放通用视图、主题和工具。
- [StepJoy/Widget](StepJoy/Widget) 写入汇总快照，[StepJoyWidgetShared](StepJoyWidgetShared) 共享格式、视图和时间线规则，[StepJoyWidget](StepJoyWidget) 提供 6 种组件。扩展只读取快照和偏好，不直接访问 SwiftData 或 HealthKit。

## 需要保持的行为

- 首次引导允许跳过授权、选线或选择伙伴，最后确认后才完成。今日活动和近七天趋势按本地自然日展示。没有可见样本时显示未知，不能据此断定用户拒绝了授权。只有步数时不推算用户里程。
- [HomeTab](StepJoy/Features/Home/HomeTab.swift) 使用系统内联导航栏，普通 iPhone 固定「首页」标题和右上角三点菜单。Duo 由系统决定横栏或竖栏，三点按钮使用 `pagePinnedAction` 直接打开原菜单，保留无障碍标签「打开菜单」。问候语和每日文案随卡片滚动，进入风景详情后使用地点标题。
- [AdaptivePage](StepJoy/Shared/Components/AdaptivePage.swift) 按容器宽度和尺寸类别分栏。常规尺寸下每栏至少 300 pt，iOS 27.1 起按 `reservedRegions(kind: .division)` 避开活动折痕。书本姿态左右分区，桌面姿态上下分区，过小区域取可用面积较大的一侧。辅助字号不并排压缩。iOS 17.6 走单栏路径，保留声明顺序。跨栏移动的选择和编辑状态放在页面层，地图始终在主栏，避免重建相机。
- [SeedData.swift](StepJoy/Features/Journey/Models/SeedData.swift) 定义 21 条基础线路和 17 个可独立选择的章节。使用 WGS-84 坐标和米制里程。导入器按内容指纹更新，环线首尾可共用地点，图标和文案按路段保留。[TravelPlaces.json](StepJoy/Shared/Artwork/TravelPlaces.json) 按唯一地点名关联 253 份绘图资料，章节共用地点编号。新增或更名时同步核对，保留已分配的编号。
- 线路页由 [CurrentJourneyCard](StepJoy/Features/Journey/Components/CurrentJourneyCard.swift) 展示线路、起终点和进度。仅卡片上的「切换线路」按钮打开线路库，完赛后显示「开启新旅程」，保留标识 `journey.routePicker`。未选线时使用「选择线路」引导。
- 运动按样本开始时间归属选线时段，含起点、不含终点。切换时刻属于新线路，晚到数据仍归原线路。未选线不累计。重置仅清除本线路的用户进度及历史计入时段，重建超越基准，保留伙伴位置、日记、手账和其他线路。
- `HealthKitManager` 用锚点发现变化，`HealthSyncService` 按选线时段和 UTC 日查询系统汇总。步数与距离分别只增加超过已计入最高值的差额。向下修正不扣回进度。同批距离跨本地午夜或区间跨手账启用时刻时，另查对应子区间，手账分配量不超过已计入的正差额。`SwiftDataProgressStore` 一次保存进度、区间汇总、手账贡献、卡片与印章、两个锚点及同步时间，失败时回滚并保留重试能力。
- `TravelJournal` 在手账启用后有新增距离时按本地日期发卡，每日最多一张。地点章按地点编号去重，完赛章按线路 UUID 去重，起点不发章。首次启用按已有进度补章，日期未知时留空。预绘和伙伴调位不能发奖。
- 晨间计划按常规目标的 70%、100%、130% 计算，限 1,000 至 100,000 步。首页、手账、组件及当日晚间提醒使用 `AppState.effectiveGoal`。次日恢复常规目标，保留已经获得的成果。
- `TravelLife` 只根据已确认行程和活动汇总结算。按本地日记录首次互动、同行前进、同行达标，按周一日期去重周挑战。亲密度跨形象共享，换装、信件与已读状态按形象保留。里程章以启用时已有进度为基准，重置不扣回。事件选择固定在当日明信片上，故事编号不能重用。
- 足迹地图只使用内置节点坐标和虚拟里程。月报、年报从本地记录汇总。风景动效仅在详情可见且前台时运行，低电量、严重发热和减弱动态效果时停用。
- 伙伴每天本地时间 06:00 至 22:00 前进，每步 0.7 米。固定模式使用设定目标，影子模式使用昨天步数。切线冻结原线路，换形象继承位置，到终点停止。手动调位不补记运动、日记或超越。长线路使用连续滑块，在写入时按 100 米取整，避免为每一档创建视图。
- 八类本地提醒由 `NotificationScheduler` 管理。每次同步写入组件快照，刷新请求单独限频。跨天清除过期的今日数值，区分快照生成时间与健康数据读取时间。

## 存储与验证

- [AppDatabase.swift](StepJoy/Core/Persistence/AppDatabase.swift) 集中声明模型。沿用 2.0 的私有 `Application Support/StepJoy.store`，2.1.1 数据模型增量添加 `JournalStart`、`JournalDistance`、`TravelEntry`、`TravelProfile`、`TravelDay` 和 `TravelLetter`，不处理更早的独立旧库。应用、预览和测试都要强引用 `ModelContainer`，直到相关模型和异步任务使用完毕，防止访问已失效的 SwiftData 对象导致进程退出。
- [Artwork](StepJoy/Shared/Artwork) 在设备上用 Core Graphics 和 Core Text 绘图。`ArtworkSession` 预测当前及后两站，`ArtworkQueue` 先满足可见页面，`ArtworkFiles` 串行读写与绘制。交互、低电量、严重发热时暂停预绘，后台不启动新绘制。内存预算 20 MiB，`Caches/TravelPreviews` 预算 30 MiB。`Application Support/TravelCollection` 单独保存已获得的原图，禁止一并清理。绘法变更须考虑旧图重建，参见[执行计划](docs/2.1执行计划.md)。
- Debug 下用 `-uiTesting` 启动独立内存库和模拟健康数据。用 `-uiDebugScreen route -routeKm 697` 检查川藏线旅程卡片，改为 `2140` 检查完赛。用 `-uiDebugScreen position -companionKm 250` 检查川藏线调位，用 `-uiDebugScreen widgetPreview` 检查组件布局，用 `-uiDebugScreen journal` 检查鸣沙山、故事和报告，用 `-uiDebugScreen friend` 检查伙伴互动。避免在用户的日常模拟器上重装或清空数据。
- 布局改动运行 `PageMetricsTests` 及相关界面测试。在 Device Hub 上用独立 iPhone Duo 模拟器检查合上、完全展开、半折及旋转，重点看三点菜单、趋势选项、搜索框与分区滚动。Xcode 27.1 下 Duo 模拟器收到 `XCUIDevice.orientation` 指令后，窗口尺寸可能不变。CI 在普通 iPhone 运行旋转用例，Duo 运行系统栏和切换章节用例，开合与旋转需用 Device Hub 实测。检查 Release 主应用和组件的 `MinimumOSVersion` 均为 17.6，最低系统另做实机验证。
- 按改动范围验证。线路或绘图表变化运行 `python3 -B support/validate_routes.py` 和导入测试。绘图与手账运行 `ArtworkTests`、`TravelJournalTests` 和 `TravelLifeTests`。涉及存储或同步时重点检查 `SwiftDataProgressStoreTests` 与 `JourneySyncTests`，页面流程见 [StepJoyUITests](StepJoyUITests)。完整测试和 Release 无签名构建命令见 [README 的验证部分](README.md#验证)，持续集成配置见 [ios-build.yml](.github/workflows/ios-build.yml)。
- 交付时说明实际验证结果和未覆盖项。真实健康授权、相册授权和写入、手表后台投递、系统通知、桌面与锁屏刷新和签名归档需单独验证。
