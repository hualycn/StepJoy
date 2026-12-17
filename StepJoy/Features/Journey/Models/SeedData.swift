//
//  SeedData.swift
//  StepJoy
//
//  职责：内置线路/节点/路段的静态种子常量（不落库的值结构定义）。
//  依赖：无。
//  被谁使用：SeedDataImporter（首次启动写入 SwiftData）。
//

import Foundation

/// 线路难度定义：easy（轻松）/ moderate（适中）/ hard（挑战）。
/// 复用 Route.swift 的 RouteDifficulty，保证 SeedData 与数据模型使用同一难度定义，
/// 避免引入语义重复的独立枚举。
typealias Difficulty = RouteDifficulty

struct SeedNodeDefinition {
    let name: String
    let emoji: String
    let description: String
    let distanceFromStart: Double
    /// 节点经纬度（WGS-84，MapKit/苹果地图坐标系；中国大陆由 MapKit 自动偏移对齐底图，不可填高德 GCJ-02）。
    /// 带默认值 nil：允许无坐标的旧调用，新建数据一律补齐。
    let latitude: Double?
    let longitude: Double?
}

struct SeedRouteDefinition {
    let name: String
    let summary: String
    let emoji: String
    let totalDistance: Double
    let difficulty: RouteDifficulty
    let nodes: [SeedNodeDefinition]
    /// 章节归属（长线路章节才有值）：父线路名 + 章序，线路库据此把章节聚合到父线路下按顺序展示。
    let chapterInfo: RouteChapterInfo?

    /// 显式初始化器：chapterInfo 带默认值，因此基础线路的定义不需要改动。
    init(
        name: String,
        summary: String,
        emoji: String,
        totalDistance: Double,
        difficulty: RouteDifficulty,
        nodes: [SeedNodeDefinition],
        chapterInfo: RouteChapterInfo? = nil
    ) {
        self.name = name
        self.summary = summary
        self.emoji = emoji
        self.totalDistance = totalDistance
        self.difficulty = difficulty
        self.nodes = nodes
        self.chapterInfo = chapterInfo
    }
}

enum SeedData {
    /// 内置内容版本：每次修改内置线路内容（新增线路 / 切分章节 / 修正里程或坐标）都要 +1。
    /// SeedDataImporter 会据此对老用户做增量同步；不升版本的话修正只对新安装生效。
    static let version = 10

    /// 线路库 = 21 条基础线路 + 17 条长线路章节。
    /// 章节由基础线路按节点区间派生（见 chapterRoutes），坐标与父线路完全共用。
    static let routes: [SeedRouteDefinition] = baseRoutes + chapterRoutes

    /// 内置内容的稳定指纹：用于兜住"改了内容却忘记把 version +1"。
    ///
    /// 为什么需要它：`version` 靠人工维护，漏写一次，老用户就永远拿不到这次内容修正，
    /// 而且没有任何报错（修正只对新安装生效）。指纹由内容本身算出，
    /// 用 FNV-1a（跨进程稳定；不能用 Swift 的 `hashValue`，它每个进程都会变）。
    static var contentFingerprint: String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        func mix(_ text: String) {
            for byte in text.utf8 {
                hash ^= UInt64(byte)
                hash = hash &* 1_099_511_628_211
            }
        }

        for route in routes {
            mix("R|\(route.name)|\(route.summary)|\(route.emoji)|\(route.totalDistance)|\(route.difficulty.rawValue)")
            mix("|\(route.chapterInfo?.parentName ?? "")|\(route.chapterInfo?.index ?? 0)|\(route.chapterInfo?.count ?? 0)")
            for node in route.nodes {
                mix("N|\(node.name)|\(node.emoji)|\(node.description)|\(node.distanceFromStart)")
                mix("|\(node.latitude ?? .nan)|\(node.longitude ?? .nan)")
            }
        }
        return String(hash, radix: 16)
    }

    // 21 条基础线路：轻松 11 条（1 个月内）/ 适中 7 条（1–3 个月）/ 挑战 3 条（3 个月以上）。
    // 里程为官方/公开报道的全程长度；节点距离为沿公路/运河/徒步线的近似里程。
    private static let baseRoutes: [SeedRouteDefinition] = [
        // MARK: 轻松（约 1 周–3 周）
        SeedRouteDefinition(
            name: "徽杭古道",
            summary: "重走千年徽商出山路，从安徽绩溪到浙江临安，翻越江南第一关与蓝天凹，古道石阶串联云海山色，新手入门首选。",
            emoji: "🥾",
            totalDistance: 20000,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "伏岭镇·江南村", emoji: "🌾", description: "旅程起点，徽商古道由此入山", distanceFromStart: 0, latitude: 30.142411, longitude: 118.750741),
                SeedNodeDefinition(name: "江南第一关", emoji: "🏯", description: "古道最险要处，明代关隘雄踞崖壁", distanceFromStart: 3000, latitude: 30.139551, longitude: 118.769331),
                SeedNodeDefinition(name: "施茶亭", emoji: "🍵", description: "古道上的古茶亭，行旅歇脚处", distanceFromStart: 4000, latitude: 30.137629, longitude: 118.774673),
                SeedNodeDefinition(name: "黄茅培", emoji: "🏡", description: "半山小村，徽派老屋错落", distanceFromStart: 8000, latitude: 30.132495, longitude: 118.791029),
                SeedNodeDefinition(name: "下雪堂", emoji: "❄️", description: "山坳里的一站，冬季常积雪", distanceFromStart: 12000, latitude: 30.133662, longitude: 118.813192),
                SeedNodeDefinition(name: "上雪堂", emoji: "🌲", description: "接近垭口的清幽林地", distanceFromStart: 13000, latitude: 30.134545, longitude: 118.822773),
                SeedNodeDefinition(name: "蓝天凹", emoji: "⛰️", description: "古道最高点，登顶豁然开朗", distanceFromStart: 14000, latitude: 30.134138, longitude: 118.828434),
                SeedNodeDefinition(name: "浙基田", emoji: "🌲", description: "徽杭古道浙川入口，松林溪谷相伴", distanceFromStart: 17000, latitude: 30.140200, longitude: 118.842000),
                SeedNodeDefinition(name: "永来村", emoji: "🏁", description: "终点村落，跨入浙江临安", distanceFromStart: 20000, latitude: 30.146519, longitude: 118.855042),
            ]
        ),
        SeedRouteDefinition(
            name: "漓江精华",
            summary: "沿漓江右岸行走，杨堤至兴坪，九马画山、黄布倒影一路相伴，尽览桂林山水甲天下。",
            emoji: "🌄",
            totalDistance: 20000,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "杨堤码头", emoji: "⛵", description: "漓江精华段起点，渡口启程", distanceFromStart: 0, latitude: 24.992953, longitude: 110.454829),
                SeedNodeDefinition(name: "浪石村", emoji: "🏘️", description: "江畔古村，山水入画", distanceFromStart: 3000, latitude: 24.977252, longitude: 110.454728),
                SeedNodeDefinition(name: "全家洲", emoji: "🌾", description: "江心洲绿洲，田园牧歌", distanceFromStart: 5000, latitude: 24.963732, longitude: 110.457969),
                SeedNodeDefinition(name: "相公山", emoji: "📸", description: "漓江第一湾观景台，云海日出胜地", distanceFromStart: 9000, latitude: 24.940000, longitude: 110.475000),
                SeedNodeDefinition(name: "九马画山", emoji: "🐎", description: "崖壁天然画作，九马奔腾", distanceFromStart: 13000, latitude: 24.919174, longitude: 110.484146),
                SeedNodeDefinition(name: "黄布倒影", emoji: "📸", description: "漓江最著名的倒影拍摄点", distanceFromStart: 17000, latitude: 24.922080, longitude: 110.514570),
                SeedNodeDefinition(name: "兴坪古镇", emoji: "🏯", description: "终点古镇，20 元人民币背景地", distanceFromStart: 20000, latitude: 24.916611, longitude: 110.530606),
            ]
        ),
        SeedRouteDefinition(
            name: "北京三环",
            summary: "沿北京三环路顺时针一圈，约 48 公里串起 CBD、使馆区、丽泽金融区、公主坟、中关村、北中轴与三元桥，用脚步丈量首都。",
            emoji: "🏙️",
            totalDistance: 48000,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "国贸桥", emoji: "🏙️", description: "起点，CBD 核心，中国尊脚下", distanceFromStart: 0, latitude: 39.909104, longitude: 116.461841),
                SeedNodeDefinition(name: "双井桥", emoji: "🏘️", description: "东三环商住商圈，富力城一带", distanceFromStart: 2000, latitude: 39.893500, longitude: 116.462000),
                SeedNodeDefinition(name: "分钟寺桥", emoji: "🌉", description: "东南三环枢纽，京沪高速起点", distanceFromStart: 5000, latitude: 39.862741, longitude: 116.454369),
                SeedNodeDefinition(name: "刘家窑桥", emoji: "🏘️", description: "南三环东段，宋家庄方向", distanceFromStart: 8000, latitude: 39.857590, longitude: 116.422104),
                SeedNodeDefinition(name: "木樨园桥", emoji: "🛍️", description: "南三环中段，百荣与大红门商圈", distanceFromStart: 10000, latitude: 39.857970, longitude: 116.399334),
                // 里程与坐标的一致性：木樨园(10.0)→玉泉营(15.0) 在三环上约 4.5 km，
                // 草桥紧邻玉泉营（约 0.5 km），因此定在 14.5 km，坐标取该段几何插值点（落在环线折线上）。
                SeedNodeDefinition(name: "草桥", emoji: "🌸", description: "南三环西段，花乡与世界花卉大观园", distanceFromStart: 14500, latitude: 39.850666, longitude: 116.351434),
                SeedNodeDefinition(name: "玉泉营桥", emoji: "🌉", description: "西南三环枢纽，京开高速起点", distanceFromStart: 15000, latitude: 39.849855, longitude: 116.346112),
                SeedNodeDefinition(name: "丽泽桥", emoji: "💼", description: "南三环西端，丽泽金融商务区", distanceFromStart: 19000, latitude: 39.867564, longitude: 116.312541),
                SeedNodeDefinition(name: "六里桥", emoji: "🚌", description: "西三环南段，六里桥交通枢纽", distanceFromStart: 21000, latitude: 39.884675, longitude: 116.310604),
                SeedNodeDefinition(name: "公主坟", emoji: "🏛️", description: "西三环中段，城乡贸易与中华世纪坛方向", distanceFromStart: 23000, latitude: 39.905985, longitude: 116.311169),
                SeedNodeDefinition(name: "航天桥", emoji: "🚀", description: "西三河北段，阜成路与海军总医院", distanceFromStart: 25000, latitude: 39.924142, longitude: 116.310133),
                SeedNodeDefinition(name: "紫竹桥", emoji: "🌳", description: "西三环北端，紫竹院公园与国家图书馆", distanceFromStart: 27000, latitude: 39.942926, longitude: 116.310388),
                SeedNodeDefinition(name: "苏州桥", emoji: "🎓", description: "西北三环枢纽，人大与中关村南", distanceFromStart: 29000, latitude: 39.963053, longitude: 116.308699),
                SeedNodeDefinition(name: "四通桥", emoji: "🛣️", description: "北三环西路，中关村大街南口", distanceFromStart: 31000, latitude: 39.965000, longitude: 116.325000),
                SeedNodeDefinition(name: "联想桥", emoji: "🛣️", description: "北三环西路，科学院南路路口", distanceFromStart: 33000, latitude: 39.967000, longitude: 116.345000),
                SeedNodeDefinition(name: "北太平庄桥", emoji: "🎓", description: "北三环西段，北师大方向", distanceFromStart: 35000, latitude: 39.968004, longitude: 116.371351),
                SeedNodeDefinition(name: "马甸桥", emoji: "🛒", description: "北三环中段，G6 京藏高速起点", distanceFromStart: 36000, latitude: 39.968301, longitude: 116.379894),
                SeedNodeDefinition(name: "安华桥", emoji: "🏟️", description: "北三环中段，北中轴与奥体方向", distanceFromStart: 37300, latitude: 39.968475, longitude: 116.394536),
                SeedNodeDefinition(name: "和平西桥", emoji: "🏘️", description: "北三环东段，雍和宫方向", distanceFromStart: 39500, latitude: 39.968532, longitude: 116.417972),
                SeedNodeDefinition(name: "三元桥", emoji: "✈️", description: "东北三环枢纽，机场高速起点", distanceFromStart: 42400, latitude: 39.958278, longitude: 116.453512),
                SeedNodeDefinition(name: "燕莎桥", emoji: "🏨", description: "东三环北段，使馆区与凯宾斯基", distanceFromStart: 44000, latitude: 39.947896, longitude: 116.461671),
                SeedNodeDefinition(name: "国贸桥", emoji: "🏁", description: "环线一周，回到起点", distanceFromStart: 48000, latitude: 39.909104, longitude: 116.461841),
            ]
        ),
        SeedRouteDefinition(
            name: "五台山大朝台",
            summary: "徒步连穿五座台顶，朝圣华北屋脊，高山草甸与古刹经幡相映，被誉为北方徒步毕业线。",
            emoji: "🛕",
            totalDistance: 50000,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "鸿门岩", emoji: "⛩️", description: "大朝台起点，五台山门户", distanceFromStart: 0, latitude: 39.056444, longitude: 113.66319),
                SeedNodeDefinition(name: "东台·望海峰", emoji: "🌅", description: "观云海日出，望海寺矗立台顶", distanceFromStart: 2000, latitude: 39.041756, longitude: 113.667663),
                SeedNodeDefinition(name: "法云寺", emoji: "🛕", description: "东台到北台途中古寺，石板路驿站", distanceFromStart: 7000, latitude: 39.060000, longitude: 113.620000),
                SeedNodeDefinition(name: "北台·叶斗峰", emoji: "🏔️", description: "华北屋脊，海拔 3061 米", distanceFromStart: 13000, latitude: 39.08115, longitude: 113.574667),
                SeedNodeDefinition(name: "中台·翠岩峰", emoji: "🛕", description: "演教寺驻锡，台顶开阔", distanceFromStart: 18000, latitude: 39.050781, longitude: 113.534691),
                SeedNodeDefinition(name: "西台·挂月峰", emoji: "🌙", description: "月挂峰顶，法雷寺钟声", distanceFromStart: 22000, latitude: 39.038006, longitude: 113.497202),
                SeedNodeDefinition(name: "狮子窝", emoji: "🦁", description: "林间古寺，琉璃塔下歇脚", distanceFromStart: 27000, latitude: 39.004333, longitude: 113.505735),
                SeedNodeDefinition(name: "金阁寺", emoji: "🛕", description: "五台山著名古刹，唐代古寺遗址", distanceFromStart: 32000, latitude: 38.980000, longitude: 113.525000),
                SeedNodeDefinition(name: "南台·锦绣峰", emoji: "🌸", description: "台顶花海，普济寺祈福", distanceFromStart: 38000, latitude: 38.924955, longitude: 113.541295),
                SeedNodeDefinition(name: "佛母洞", emoji: "🕳️", description: "山崖洞窟，朝台必经之地", distanceFromStart: 41000, latitude: 38.938678, longitude: 113.56821),
                SeedNodeDefinition(name: "台怀镇", emoji: "🏘️", description: "终点，五台山佛国中心", distanceFromStart: 50000, latitude: 39.003192, longitude: 113.595228),
            ]
        ),
        SeedRouteDefinition(
            name: "长城徒步",
            summary: "从金山岭到司马台，行走明长城最精华的完整段落，敌楼密布，城墙蜿蜒于燕山之脊。",
            emoji: "🧱",
            totalDistance: 20000,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "金山岭·砖垛口", emoji: "🧱", description: "登上长城，明代砖垛口", distanceFromStart: 0, latitude: 40.686968, longitude: 117.243918),
                SeedNodeDefinition(name: "小金山楼", emoji: "⛩️", description: "金山岭标志性敌楼", distanceFromStart: 3000, latitude: 40.683465, longitude: 117.278498),
                SeedNodeDefinition(name: "大金山楼", emoji: "🏯", description: "最高大的敌楼，视野开阔", distanceFromStart: 4000, latitude: 40.683480, longitude: 117.292523),
                SeedNodeDefinition(name: "将军楼", emoji: "🏯", description: "双层敌楼，将军驻守处", distanceFromStart: 6000, latitude: 40.680501, longitude: 117.308560),
                SeedNodeDefinition(name: "司马台·天梯", emoji: "🪜", description: "长城最险的直壁阶梯", distanceFromStart: 9000, latitude: 40.658241, longitude: 117.28747500),
                SeedNodeDefinition(name: "仙女楼", emoji: "🧚", description: "险峰上的玲珑敌楼", distanceFromStart: 14000, latitude: 40.671539, longitude: 117.332625),
                SeedNodeDefinition(name: "望京楼", emoji: "🔭", description: "长城制高点，晴日可望京城", distanceFromStart: 15000, latitude: 40.668548, longitude: 117.338642),
                SeedNodeDefinition(name: "古北水镇", emoji: "🏘️", description: "终点，长城脚下的水镇", distanceFromStart: 20000, latitude: 40.654264, longitude: 117.277314),
            ]
        ),

        SeedRouteDefinition(
            name: "厦门环岛路",
            summary: "沿厦门环岛路从白城沙滩走到五通码头，曾厝垵、椰风寨、会展中心、五缘湾一路串起海岛海岸线，用脚步丈量鹭岛。",
            emoji: "🌊",
            totalDistance: 33000,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "白城沙滩", emoji: "🌊", description: "起点，厦大南侧，环岛路西端", distanceFromStart: 0, latitude: 24.4323, longitude: 118.1009),
                SeedNodeDefinition(name: "曾厝垵", emoji: "🏘️", description: "文创渔村，环岛路经典歇脚点", distanceFromStart: 4000, latitude: 24.4253, longitude: 118.1254),
                SeedNodeDefinition(name: "白石炮台遗址", emoji: "🏯", description: "溪头下海岸，清代炮台遗址", distanceFromStart: 7000, latitude: 24.4224, longitude: 118.1369),
                SeedNodeDefinition(name: "椰风寨", emoji: "🌴", description: "环岛路中段滨海景区", distanceFromStart: 10000, latitude: 24.4426, longitude: 118.1619),
                SeedNodeDefinition(name: "黄厝海滨", emoji: "🏖️", description: "环岛路最佳海岸线之一", distanceFromStart: 13000, latitude: 24.4434, longitude: 118.1637),
                SeedNodeDefinition(name: "会展中心", emoji: "🏟️", description: "国际会展中心，环岛路东段地标", distanceFromStart: 16300, latitude: 24.4676, longitude: 118.1831),
                SeedNodeDefinition(name: "观音山沙滩", emoji: "🏝️", description: "商务区旁的宽阔沙滩", distanceFromStart: 19000, latitude: 24.4908, longitude: 118.1994),
                SeedNodeDefinition(name: "五缘湾湿地公园", emoji: "🦆", description: "环岛路跨五缘湾，湿地与帆船港在侧", distanceFromStart: 28000, latitude: 24.5161, longitude: 118.1781),
                SeedNodeDefinition(name: "五通灯塔公园", emoji: "🗼", description: "环岛路东端灯塔地标", distanceFromStart: 31000, latitude: 24.5238, longitude: 118.1930),
                SeedNodeDefinition(name: "五通码头", emoji: "🏁", description: "终点，五通客运码头", distanceFromStart: 33000, latitude: 24.5304, longitude: 118.1931)
            ]
        ),
        SeedRouteDefinition(
            name: "深圳湾公园",
            summary: "沿深圳湾滨海休闲带从红树林走到海上世界，观桥、看海、看日出，一条世界级的城市滨海步道。",
            emoji: "🌉",
            totalDistance: 17000,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "红树林海滨生态公园", emoji: "🌳", description: "起点，候鸟保护区", distanceFromStart: 0, latitude: 22.5221, longitude: 113.9981),
                SeedNodeDefinition(name: "白鹭坡", emoji: "🦢", description: "观鸟坡地，深圳湾北段", distanceFromStart: 2500, latitude: 22.5192, longitude: 113.9722),
                SeedNodeDefinition(name: "日出剧场", emoji: "🌅", description: "环形剧场，日出打卡地", distanceFromStart: 6000, latitude: 22.4991, longitude: 113.9523),
                SeedNodeDefinition(name: "婚庆公园", emoji: "💒", description: "滨海婚庆主题园区", distanceFromStart: 8500, latitude: 22.4915, longitude: 113.9524),
                SeedNodeDefinition(name: "观桥公园", emoji: "🌉", description: "深圳湾大桥最佳观景点", distanceFromStart: 10000, latitude: 22.4883, longitude: 113.9520),
                SeedNodeDefinition(name: "运动公园", emoji: "⚽", description: "运动主题滨水区", distanceFromStart: 12000, latitude: 22.4862, longitude: 113.9470),
                SeedNodeDefinition(name: "蛇口渔港", emoji: "⛵", description: "渔港码头，海鲜与船影", distanceFromStart: 15000, latitude: 22.4823, longitude: 113.9298),
                SeedNodeDefinition(name: "海上世界", emoji: "🚢", description: "终点，明华轮地标", distanceFromStart: 17000, latitude: 22.4830, longitude: 113.9170)
            ]
        ),
        SeedRouteDefinition(
            name: "苏州环古城河步道",
            summary: "沿护城河环苏州古城一周，相门、阊门、盘门等十座城门串起两千五百年的水城记忆。",
            emoji: "🏯",
            totalDistance: 15500,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "相门", emoji: "🏯", description: "起点，古城东门，城墙遗址公园", distanceFromStart: 0, latitude: 31.3130, longitude: 120.6403),
                SeedNodeDefinition(name: "娄门", emoji: "🏮", description: "东北城门，沿河枕水人家", distanceFromStart: 2000, latitude: 31.3250, longitude: 120.6396),
                SeedNodeDefinition(name: "齐门", emoji: "🏮", description: "北部门户，古桥码头", distanceFromStart: 4000, latitude: 31.3299, longitude: 120.6320),
                SeedNodeDefinition(name: "平门", emoji: "🚪", description: "北城墙新辟城门，近苏州站", distanceFromStart: 5750, latitude: 31.3264, longitude: 120.6110),
                SeedNodeDefinition(name: "阊门", emoji: "🏯", description: "西隅重门，《红楼梦》开篇地", distanceFromStart: 7500, latitude: 31.3151, longitude: 120.6056),
                SeedNodeDefinition(name: "胥门", emoji: "🏯", description: "春秋伍子胥筑城处，万年桥", distanceFromStart: 9500, latitude: 31.2974, longitude: 120.6125),
                SeedNodeDefinition(name: "盘门", emoji: "🗼", description: "水陆城门，瑞光塔与吴门桥", distanceFromStart: 10600, latitude: 31.2880, longitude: 120.6151),
                SeedNodeDefinition(name: "南门", emoji: "🌉", description: "人民桥，南门商圈与古运河风光带", distanceFromStart: 11600, latitude: 31.2864, longitude: 120.6254),
                SeedNodeDefinition(name: "蛇门", emoji: "🐍", description: "东南角门，桂花公园畔", distanceFromStart: 13220, latitude: 31.2908, longitude: 120.6449),
                SeedNodeDefinition(name: "葑门", emoji: "🌾", description: "东南城门，沿河老街", distanceFromStart: 13930, latitude: 31.2979, longitude: 120.6474),
                SeedNodeDefinition(name: "相门", emoji: "🏁", description: "环线一周，回到起点", distanceFromStart: 15500, latitude: 31.3130, longitude: 120.6403)
            ]
        ),
        SeedRouteDefinition(
            name: "西湖环湖",
            summary: "环西湖一周，断桥、苏堤、雷峰塔、柳浪闻莺，走遍三面云山一面城。",
            emoji: "🪷",
            totalDistance: 15000,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "断桥残雪", emoji: "🌉", description: "起点，白堤东端，西湖十景之首", distanceFromStart: 0, latitude: 30.2592, longitude: 120.1521),
                SeedNodeDefinition(name: "平湖秋月", emoji: "🌙", description: "白堤西端，观月胜地", distanceFromStart: 1200, latitude: 30.2519, longitude: 120.1463),
                SeedNodeDefinition(name: "孤山·西泠桥", emoji: "🏯", description: "孤山北麓，西泠印社", distanceFromStart: 2500, latitude: 30.2517, longitude: 120.1387),
                SeedNodeDefinition(name: "曲院风荷", emoji: "🪷", description: "北山街西段，夏日荷风", distanceFromStart: 4200, latitude: 30.2499, longitude: 120.1334),
                SeedNodeDefinition(name: "杨公堤·郭庄", emoji: "🌳", description: "杨公堤北口，园林与杉林", distanceFromStart: 6200, latitude: 30.2441, longitude: 120.1318),
                SeedNodeDefinition(name: "花港观鱼", emoji: "🐟", description: "苏堤南端，观鱼胜景", distanceFromStart: 8200, latitude: 30.2300, longitude: 120.1390),
                SeedNodeDefinition(name: "苏堤南口·太子湾", emoji: "🌷", description: "苏堤与南山路交汇，花海", distanceFromStart: 10200, latitude: 30.2288, longitude: 120.1457),
                SeedNodeDefinition(name: "雷峰塔", emoji: "🗼", description: "南岸地标，白蛇传说", distanceFromStart: 11500, latitude: 30.2316, longitude: 120.1497),
                SeedNodeDefinition(name: "柳浪闻莺", emoji: "🐦", description: "南山路东段，柳浪与莺啼", distanceFromStart: 13400, latitude: 30.2396, longitude: 120.1558),
                SeedNodeDefinition(name: "湖滨·断桥", emoji: "🏁", description: "环湖一周，回到起点", distanceFromStart: 15000, latitude: 30.2522, longitude: 120.1643)
            ]
        ),
        SeedRouteDefinition(
            name: "西安城墙环线",
            summary: "沿西安明城墙走完一整圈，永宁门、安定门、安远门、长乐门四门相对，触摸六百年古城砖。",
            emoji: "🏰",
            totalDistance: 13700,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "南门·永宁门", emoji: "🏯", description: "起点，城墙正南门，规格最高", distanceFromStart: 0, latitude: 34.2520, longitude: 108.9470),
                SeedNodeDefinition(name: "西南城角", emoji: "🏰", description: "城角角楼，护城河拐点", distanceFromStart: 2000, latitude: 34.2516, longitude: 108.9252),
                SeedNodeDefinition(name: "西门·安定门", emoji: "🏯", description: "城墙正西门", distanceFromStart: 3700, latitude: 34.2594, longitude: 108.9251),
                SeedNodeDefinition(name: "西北城角", emoji: "🏰", description: "城角角楼，西北望长安", distanceFromStart: 5500, latitude: 34.2755, longitude: 108.9252),
                SeedNodeDefinition(name: "北门·安远门", emoji: "🏯", description: "城墙正北门", distanceFromStart: 7300, latitude: 34.2759, longitude: 108.9470),
                SeedNodeDefinition(name: "东北城角", emoji: "🏰", description: "城角角楼，近大明宫遗址", distanceFromStart: 9200, latitude: 34.2763, longitude: 108.9713),
                SeedNodeDefinition(name: "东门·长乐门", emoji: "🏯", description: "城墙正东门", distanceFromStart: 10900, latitude: 34.2593, longitude: 108.9712),
                SeedNodeDefinition(name: "东南城角", emoji: "🏰", description: "城角角楼", distanceFromStart: 11600, latitude: 34.2524, longitude: 108.9713),
                SeedNodeDefinition(name: "南门·永宁门", emoji: "🏁", description: "环线一周，回到起点", distanceFromStart: 13700, latitude: 34.2520, longitude: 108.9470)
            ]
        ),
        SeedRouteDefinition(
            name: "北京中轴线",
            summary: "从钟鼓楼一路向南到永定门，穿过景山、故宫、天安门与正阳门，行走在世界遗产中轴线上。",
            emoji: "🥁",
            totalDistance: 9900,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "钟鼓楼", emoji: "🥁", description: "起点，中轴线北端点", distanceFromStart: 0, latitude: 39.9416, longitude: 116.3959),
                SeedNodeDefinition(name: "地安门", emoji: "🏮", description: "皇城北门旧址，地安门外大街", distanceFromStart: 1900, latitude: 39.9334, longitude: 116.3963),
                SeedNodeDefinition(name: "景山·万春亭", emoji: "⛰️", description: "中轴制高点，俯瞰故宫", distanceFromStart: 2700, latitude: 39.9249, longitude: 116.3967),
                SeedNodeDefinition(name: "故宫·神武门", emoji: "🏯", description: "紫禁城北门", distanceFromStart: 3500, latitude: 39.9223, longitude: 116.3968),
                SeedNodeDefinition(name: "故宫·午门", emoji: "🏯", description: "紫禁城正门，经故宫内中轴线", distanceFromStart: 5000, latitude: 39.9135, longitude: 116.3978),
                SeedNodeDefinition(name: "天安门广场", emoji: "🇨🇳", description: "广场与国旗，中轴核心", distanceFromStart: 5900, latitude: 39.9041, longitude: 116.3977),
                SeedNodeDefinition(name: "正阳门·前门", emoji: "🏯", description: "内城正门，前门大街北端", distanceFromStart: 6900, latitude: 39.9006, longitude: 116.3979),
                SeedNodeDefinition(name: "天桥", emoji: "🌉", description: "老北京杂耍地，天桥文化", distanceFromStart: 8600, latitude: 39.8835, longitude: 116.3990),
                SeedNodeDefinition(name: "永定门", emoji: "🏁", description: "终点，中轴线南端点", distanceFromStart: 9900, latitude: 39.8725, longitude: 116.3994)
            ]
        ),

        // MARK: 适中（约 1–3 个月）
        SeedRouteDefinition(
            name: "环千岛湖",
            summary: "沿千岛湖环湖绿道骑行一周，湖光山色、岛屿星罗，串联城市与乡村，是长三角最经典的环湖路线。",
            emoji: "🚴",
            totalDistance: 150000,
            difficulty: .moderate,
            nodes: [
                SeedNodeDefinition(name: "千岛湖镇·秀水广场", emoji: "🏙️", description: "环湖起点，湖滨城市客厅", distanceFromStart: 0, latitude: 29.613415, longitude: 119.0431730),
                SeedNodeDefinition(name: "排岭半岛", emoji: "🏝️", description: "湖岸半岛，绿道入画", distanceFromStart: 5000, latitude: 29.587620, longitude: 119.065214),
                SeedNodeDefinition(name: "上江埠大桥", emoji: "🌉", description: "跨湖大桥，湖风扑面", distanceFromStart: 19000, latitude: 29.529786, longitude: 118.97287700),
                SeedNodeDefinition(name: "汾口镇", emoji: "🏞️", description: "西南湖岸重镇，田园风光", distanceFromStart: 73000, latitude: 29.434444, longitude: 118.544444),
                SeedNodeDefinition(name: "姜家镇", emoji: "🏯", description: "狮城故里，水下古城故事", distanceFromStart: 89000, latitude: 29.471566, longitude: 118.67195),
                SeedNodeDefinition(name: "界首乡", emoji: "🏘️", description: "湖湾渔村，果林环绕", distanceFromStart: 108000, latitude: 29.544038, longitude: 118.794402),
                SeedNodeDefinition(name: "竹里村", emoji: "🌲", description: "森林绿道，天然氧吧", distanceFromStart: 111000, latitude: 29.526229, longitude: 118.779991),
                SeedNodeDefinition(name: "千岛湖大桥", emoji: "🌉", description: "回程跨湖大桥", distanceFromStart: 147000, latitude: 29.637796, longitude: 119.042016),
                SeedNodeDefinition(name: "千岛湖镇·秀水广场", emoji: "🏙️", description: "环湖一周，回到起点", distanceFromStart: 150000, latitude: 29.613415, longitude: 119.0431730),
            ]
        ),
        SeedRouteDefinition(
            name: "长江三峡",
            summary: "从宜昌南津关溯江而上至奉节白帝城，穿越西陵、巫、瞿塘三峡，一条诗词里的山水走廊。",
            emoji: "🚢",
            totalDistance: 193000,
            difficulty: .moderate,
            nodes: [
                SeedNodeDefinition(name: "宜昌·南津关", emoji: "🏙️", description: "三峡东端门户，江出南津", distanceFromStart: 0, latitude: 30.760711, longitude: 111.280109),
                SeedNodeDefinition(name: "三峡大坝·坛子岭", emoji: "🌉", description: "世界级水利工程，高峡平湖", distanceFromStart: 29000, latitude: 30.808989, longitude: 111.001353),
                SeedNodeDefinition(name: "秭归·屈原故里", emoji: "🏯", description: "屈子故乡，楚辞发源之地", distanceFromStart: 31000, latitude: 30.82765, longitude: 110.99010),
                SeedNodeDefinition(name: "香溪", emoji: "📚", description: "昭君故里，溪水留香", distanceFromStart: 60000, latitude: 30.982688, longitude: 110.765195),
                SeedNodeDefinition(name: "巴东·神农溪", emoji: "🌊", description: "纤夫古道，峡谷溪流", distanceFromStart: 105000, latitude: 31.03944, longitude: 110.331981),
                SeedNodeDefinition(name: "巫山·神女峰", emoji: "🏔️", description: "巫峡十二峰，神女伫立", distanceFromStart: 136000, latitude: 31.052779, longitude: 110.025007),
                SeedNodeDefinition(name: "大昌古镇", emoji: "🏯", description: "三峡库区保存最完好的古镇", distanceFromStart: 150000, latitude: 31.08058, longitude: 109.8882),
                SeedNodeDefinition(name: "瞿塘峡·夔门", emoji: "🏜️", description: "夔门天下雄，十元纸币背景", distanceFromStart: 180500, latitude: 31.038644, longitude: 109.586865),
                SeedNodeDefinition(name: "白帝城", emoji: "🏯", description: "诗城托孤，刘备托孤之地", distanceFromStart: 182000, latitude: 31.043981, longitude: 109.5736380),
                SeedNodeDefinition(name: "奉节", emoji: "🏁", description: "三峡终点，诗城奉节", distanceFromStart: 193000, latitude: 31.02, longitude: 109.47),
            ]
        ),
        SeedRouteDefinition(
            name: "呼伦贝尔草原",
            summary: "从海拉尔穿越大草原到满洲里，呼和诺尔、呼伦湖一路相伴，天苍苍野茫茫的北国风光。",
            emoji: "🐎",
            // 里程按节点坐标重算（原 200 km 小于各段直线距离之和，属数据错误）：
            // 各节点里程 = 沿坐标的累计直线距离向上取整，保证"里程 ≥ 直线距离"这一物理约束成立。
            totalDistance: 298000,
            difficulty: .moderate,
            nodes: [
                SeedNodeDefinition(name: "海拉尔·成吉思汗广场", emoji: "🏙️", description: "草原门户，呼伦贝尔首府", distanceFromStart: 0, latitude: 49.234715, longitude: 119.8245420),
                SeedNodeDefinition(name: "呼和诺尔湖", emoji: "🌊", description: "草原明珠，湖水如镜", distanceFromStart: 45000, latitude: 49.275093, longitude: 119.212111),
                // 西乌珠尔在巴尔虎草原以东，行进方向自东向西，顺序与原数据相反，此处已修正。
                SeedNodeDefinition(name: "西乌珠尔", emoji: "🏘️", description: "草原小镇，牧民驿站", distanceFromStart: 95000, latitude: 49.47489, longitude: 118.592051),
                SeedNodeDefinition(name: "巴尔虎草原", emoji: "⛺", description: "辽阔草场，牛羊成群", distanceFromStart: 134000, latitude: 49.499373, longitude: 118.051747),
                SeedNodeDefinition(name: "呼伦湖", emoji: "🦢", description: "北方第一大湖，候鸟天堂", distanceFromStart: 208000, latitude: 48.961845, longitude: 117.449503),
                SeedNodeDefinition(name: "扎赉诺尔·猛犸公园", emoji: "🦣", description: "猛犸象故乡，史前遗迹", distanceFromStart: 270000, latitude: 49.498412, longitude: 117.677857),
                SeedNodeDefinition(name: "满洲里·套娃广场", emoji: "🎎", description: "中俄风情，套娃地标", distanceFromStart: 290000, latitude: 49.591404, longitude: 117.446432),
                SeedNodeDefinition(name: "满洲里·国门", emoji: "🏰", description: "终点，国门巍峨", distanceFromStart: 298000, latitude: 49.628363, longitude: 117.354983),
            ]
        ),
        SeedRouteDefinition(
            name: "环太湖",
            summary: "顺时针环太湖一周，无锡、苏州、湖州、宜兴串珠成线，江南水乡与湖光绿道相映。",
            emoji: "🌊",
            totalDistance: 320000,
            difficulty: .moderate,
            nodes: [
                SeedNodeDefinition(name: "无锡·鼋头渚", emoji: "🌸", description: "太湖第一名胜，樱花胜地", distanceFromStart: 0, latitude: 31.525, longitude: 120.214444),
                SeedNodeDefinition(name: "太湖一号公路", emoji: "🛣️", description: "沿湖景观公路，湖风拂面", distanceFromStart: 39000, latitude: 31.293161, longitude: 120.434643),
                SeedNodeDefinition(name: "苏州·西山岛", emoji: "🏝️", description: "太湖第一大岛，果茶飘香", distanceFromStart: 67000, latitude: 31.13193, longitude: 120.27223),
                SeedNodeDefinition(name: "湖州·月亮湾", emoji: "🌙", description: "南太湖地标，月亮酒店", distanceFromStart: 96000, latitude: 30.957332, longitude: 120.108167),
                SeedNodeDefinition(name: "长兴", emoji: "🍵", description: "茶乡竹海，紫笋飘香", distanceFromStart: 120000, latitude: 31.027857, longitude: 119.906647),
                SeedNodeDefinition(name: "宜兴·丁蜀", emoji: "🏺", description: "紫砂之都，陶都古韵", distanceFromStart: 162000, latitude: 31.340711, longitude: 119.823166),
                SeedNodeDefinition(name: "常州·竺山湖", emoji: "🏖️", description: "湖湾度假区，湿地公园", distanceFromStart: 194000, latitude: 31.478194, longitude: 120.064912),
                SeedNodeDefinition(name: "无锡·马山", emoji: "🏝️", description: "灵山大佛，湖滨半岛", distanceFromStart: 201000, latitude: 31.465468, longitude: 120.117944),
                SeedNodeDefinition(name: "苏州·东山岛", emoji: "🌾", description: "枇杷杨梅之乡，古村环湖", distanceFromStart: 259000, latitude: 31.087112, longitude: 120.401735),
                SeedNodeDefinition(name: "无锡·鼋头渚", emoji: "🌸", description: "环湖一周，回到起点", distanceFromStart: 320000, latitude: 31.525, longitude: 120.214444),
            ]
        ),
        SeedRouteDefinition(
            name: "环青海湖",
            summary: "顺时针环行中国最大咸水湖，草原、花海、雪山、圣湖一路铺展，骑行者的朝圣之路。",
            emoji: "🚴",
            totalDistance: 360000,
            difficulty: .moderate,
            nodes: [
                SeedNodeDefinition(name: "西海镇", emoji: "🏘️", description: "原子城，环湖起点", distanceFromStart: 0, latitude: 36.997006, longitude: 100.819293),
                SeedNodeDefinition(name: "金沙湾", emoji: "🏜️", description: "湖畔沙漠，金色沙丘", distanceFromStart: 32000, latitude: 36.779985, longitude: 100.711522),
                SeedNodeDefinition(name: "湖东种羊场", emoji: "🐑", description: "湖东牧场，高原牧场风光", distanceFromStart: 55000, latitude: 36.628866, longitude: 100.808541),
                SeedNodeDefinition(name: "二郎剑", emoji: "🚣", description: "湖中半岛，青海湖地标", distanceFromStart: 95000, latitude: 36.626, longitude: 100.4410),
                SeedNodeDefinition(name: "江西沟", emoji: "🌾", description: "湖畔小镇，油菜花田", distanceFromStart: 106000, latitude: 36.600022, longitude: 100.346577),
                SeedNodeDefinition(name: "黑马河", emoji: "🌄", description: "观日出胜地，湖面日出", distanceFromStart: 171000, latitude: 36.749960, longitude: 99.781394),
                SeedNodeDefinition(name: "石乃亥", emoji: "🏡", description: "湖畔村庄，经幡猎猎", distanceFromStart: 194000, latitude: 36.899979, longitude: 99.671279),
                SeedNodeDefinition(name: "鸟岛", emoji: "🦢", description: "候鸟天堂，万鸟齐飞", distanceFromStart: 212000, latitude: 36.960043, longitude: 99.821328),
                SeedNodeDefinition(name: "泉吉乡", emoji: "🌊", description: "环湖西路，湖天一色", distanceFromStart: 233000, latitude: 37.055091, longitude: 99.966308),
                SeedNodeDefinition(name: "刚察", emoji: "🏞️", description: "藏城刚察，湟鱼洄游", distanceFromStart: 274000, latitude: 37.32547, longitude: 100.145833),
                SeedNodeDefinition(name: "哈尔盖", emoji: "🛤️", description: "铁路小镇，星空观测点", distanceFromStart: 302000, latitude: 37.200424, longitude: 100.351611),
                SeedNodeDefinition(name: "甘子河", emoji: "🌿", description: "草原河谷，牧歌悠扬", distanceFromStart: 323000, latitude: 37.137193, longitude: 100.522406),
                SeedNodeDefinition(name: "西海镇", emoji: "🏘️", description: "环湖一周，回到起点", distanceFromStart: 360000, latitude: 36.997006, longitude: 100.819293),
            ]
        ),
        SeedRouteDefinition(
            name: "滇西北茶马古道",
            summary: "从大理经丽江到香格里拉，重走茶马古道，苍山洱海、古城古镇、雪山峡谷一路相随。",
            emoji: "🐫",
            totalDistance: 360000,
            difficulty: .moderate,
            nodes: [
                SeedNodeDefinition(name: "大理古城", emoji: "🏯", description: "南诏古都，风花雪月", distanceFromStart: 0, latitude: 25.589517, longitude: 100.226898),
                SeedNodeDefinition(name: "洱海·才村", emoji: "🌊", description: "洱海湖畔，白族渔村", distanceFromStart: 17000, latitude: 25.726957, longitude: 100.191160),
                SeedNodeDefinition(name: "喜洲古镇", emoji: "🏘️", description: "白族民居，稻田环绕", distanceFromStart: 33000, latitude: 25.846990, longitude: 100.126285),
                SeedNodeDefinition(name: "双廊", emoji: "📸", description: "洱海东岸，艺术家小镇", distanceFromStart: 48000, latitude: 25.946796, longitude: 100.201147),
                SeedNodeDefinition(name: "洱源温泉", emoji: "♨️", description: "温泉之乡，古道驿站", distanceFromStart: 82000, latitude: 26.106505, longitude: 99.950961),
                SeedNodeDefinition(name: "剑川·沙溪古镇", emoji: "🏯", description: "茶马古道上幸存的古集市", distanceFromStart: 111000, latitude: 26.326412, longitude: 99.831006),
                SeedNodeDefinition(name: "丽江古城", emoji: "🏮", description: "世界遗产，小桥流水", distanceFromStart: 191000, latitude: 26.8721, longitude: 100.2299),
                SeedNodeDefinition(name: "束河古镇", emoji: "🏡", description: "茶马古道重镇，清泉穿街", distanceFromStart: 197000, latitude: 26.921494, longitude: 100.206163),
                SeedNodeDefinition(name: "拉市海", emoji: "🦢", description: "高原湿地，候鸟栖居", distanceFromStart: 204000, latitude: 26.896594, longitude: 100.146282),
                SeedNodeDefinition(name: "长江第一湾", emoji: "🌉", description: "金沙江大拐弯，石鼓镇", distanceFromStart: 232000, latitude: 26.881264, longitude: 99.890927),
                SeedNodeDefinition(name: "虎跳峡镇", emoji: "⛰️", description: "峡谷入口，雪山对峙", distanceFromStart: 271000, latitude: 27.181596, longitude: 100.026216),
                SeedNodeDefinition(name: "小中甸花海", emoji: "🌸", description: "高原花海，藏式田园", distanceFromStart: 307000, latitude: 27.416467, longitude: 99.831032),
                SeedNodeDefinition(name: "香格里拉·独克宗古城", emoji: "🕌", description: "终点，月光之城", distanceFromStart: 360000, latitude: 27.845259, longitude: 99.741478),
            ]
        ),
        SeedRouteDefinition(
            name: "海南东线",
            summary: "从海口沿东海岸骑行到三亚，椰林、海湾、渔港与热带风情一路铺展，国内长途骑行的入门线。",
            emoji: "🌴",
            totalDistance: 400000,
            difficulty: .moderate,
            nodes: [
                SeedNodeDefinition(name: "海口·骑楼老街", emoji: "🏯", description: "南洋骑楼，海岛门户", distanceFromStart: 0, latitude: 20.039708, longitude: 110.344604),
                SeedNodeDefinition(name: "文昌·东郊椰林", emoji: "🥥", description: "万亩椰林，椰风海韵", distanceFromStart: 96000, latitude: 19.530677, longitude: 110.864306),
                SeedNodeDefinition(name: "琼海·博鳌", emoji: "🌊", description: "亚洲论坛，玉带滩", distanceFromStart: 156000, latitude: 19.165278, longitude: 110.592778),
                SeedNodeDefinition(name: "万宁·兴隆咖啡", emoji: "☕", description: "侨乡咖啡，热带田园", distanceFromStart: 234000, latitude: 18.735501, longitude: 110.1976720),
                SeedNodeDefinition(name: "石梅湾", emoji: "🏖️", description: "一半椰林一半海，最美海湾", distanceFromStart: 248000, latitude: 18.661922, longitude: 110.27209),
                SeedNodeDefinition(name: "分界洲岛", emoji: "🏝️", description: "热带与亚热带分界", distanceFromStart: 262000, latitude: 18.579911, longitude: 110.201325),
                SeedNodeDefinition(name: "陵水·清水湾", emoji: "🌅", description: "会唱歌的沙滩", distanceFromStart: 313000, latitude: 18.403973, longitude: 109.854353),
                SeedNodeDefinition(name: "海棠湾", emoji: "🌴", description: "国家海岸，椰影婆娑", distanceFromStart: 326000, latitude: 18.402025, longitude: 109.748358),
                SeedNodeDefinition(name: "亚龙湾", emoji: "🏖️", description: "天下第一湾，白沙碧海", distanceFromStart: 355000, latitude: 18.2025, longitude: 109.684167),
                SeedNodeDefinition(name: "大东海", emoji: "🏄", description: "三亚湾畔，活力沙滩", distanceFromStart: 376000, latitude: 18.218283, longitude: 109.524060),
                SeedNodeDefinition(name: "三亚·天涯海角", emoji: "⛵", description: "终点，天之涯海之角", distanceFromStart: 400000, latitude: 18.29339, longitude: 109.351549),
            ]
        ),

        // MARK: 挑战（约 3 个月以上）
        SeedRouteDefinition(
            name: "河西走廊·丝路古道",
            summary: "从兰州沿河西走廊西行至敦煌，武威、张掖、嘉峪关、敦煌串起两千年丝路文明。",
            emoji: "🐫",
            totalDistance: 1148000,
            difficulty: .hard,
            nodes: [
                SeedNodeDefinition(name: "兰州·黄河铁桥", emoji: "🌉", description: "中山桥，黄河第一桥", distanceFromStart: 0, latitude: 36.064710, longitude: 103.817444),
                SeedNodeDefinition(name: "河口古镇", emoji: "🏯", description: "黄河古渡，丝路门户", distanceFromStart: 20000, latitude: 36.059590, longitude: 103.592234),
                SeedNodeDefinition(name: "天祝", emoji: "🏔️", description: "高原藏乡，乌鞘岭门户", distanceFromStart: 129000, latitude: 36.980351, longitude: 103.142407),
                SeedNodeDefinition(name: "乌鞘岭", emoji: "⛰️", description: "河西走廊东端，丝路咽喉", distanceFromStart: 156000, latitude: 37.120108, longitude: 102.891799),
                SeedNodeDefinition(name: "武威·雷台汉墓", emoji: "🐎", description: "铜奔马出土地，马踏飞燕", distanceFromStart: 248000, latitude: 37.930281, longitude: 102.636710),
                SeedNodeDefinition(name: "永昌·骊靬古城", emoji: "🏯", description: "古罗马军团传说之城", distanceFromStart: 315000, latitude: 38.240277, longitude: 101.971854),
                SeedNodeDefinition(name: "山丹军马场", emoji: "🐴", description: "亚洲最大马场，祁连山下", distanceFromStart: 394000, latitude: 38.000577, longitude: 101.102097),
                SeedNodeDefinition(name: "张掖·七彩丹霞", emoji: "🎨", description: "彩色丘陵，大地调色盘", distanceFromStart: 530000, latitude: 38.960695, longitude: 100.116727),
                SeedNodeDefinition(name: "张掖·大佛寺", emoji: "🛕", description: "西夏国寺，卧佛安详", distanceFromStart: 559000, latitude: 38.930630, longitude: 100.456689),
                SeedNodeDefinition(name: "高台", emoji: "🏘️", description: "河西粮仓，黑河绿洲", distanceFromStart: 633000, latitude: 39.380664, longitude: 99.821414),
                SeedNodeDefinition(name: "酒泉·鼓楼", emoji: "🏯", description: "肃州鼓楼，丝路重镇", distanceFromStart: 752000, latitude: 39.735821, longitude: 98.495632),
                SeedNodeDefinition(name: "嘉峪关·天下雄关", emoji: "🏯", description: "万里长城西端，天下第一雄关", distanceFromStart: 770000, latitude: 39.77313, longitude: 98.289152),
                SeedNodeDefinition(name: "玉门市", emoji: "⛏️", description: "石油之城，春风不度", distanceFromStart: 831000, latitude: 39.825625, longitude: 97.570453),
                SeedNodeDefinition(name: "瓜州·榆林窟", emoji: "🛕", description: "敦煌姊妹窟，壁画精美", distanceFromStart: 963000, latitude: 40.060865, longitude: 96.035948),
                SeedNodeDefinition(name: "锁阳城", emoji: "🏯", description: "唐代古城遗址，丝路驿站", distanceFromStart: 988000, latitude: 40.250831, longitude: 96.200740),
                SeedNodeDefinition(name: "敦煌·鸣沙山月牙泉", emoji: "🌙", description: "沙泉共生，沙漠奇观", distanceFromStart: 1118000, latitude: 40.085639, longitude: 94.671062),
                SeedNodeDefinition(name: "莫高窟", emoji: "🏛️", description: "千佛洞，世界艺术宝库", distanceFromStart: 1131000, latitude: 40.035677, longitude: 94.811121),
                SeedNodeDefinition(name: "敦煌", emoji: "🏁", description: "丝路终点，飞天故乡", distanceFromStart: 1148000, latitude: 40.142141, longitude: 94.66201),
            ]
        ),
        SeedRouteDefinition(
            name: "京杭大运河",
            summary: "从北京到杭州，沿世界最长人工运河南下，六省市、五大水系，两千年漕运文化一脉贯通。",
            emoji: "🚢",
            totalDistance: 1660000,
            difficulty: .hard,
            nodes: [
                SeedNodeDefinition(name: "北京·什刹海", emoji: "🏛️", description: "京杭大运河北端点", distanceFromStart: 0, latitude: 39.941893, longitude: 116.385121),
                SeedNodeDefinition(name: "通州·大运河公园", emoji: "🚤", description: "大运河北京段起点", distanceFromStart: 30000, latitude: 39.916147, longitude: 116.685952),
                SeedNodeDefinition(name: "天津·杨柳青", emoji: "🎡", description: "年画之乡，运河古镇", distanceFromStart: 141000, latitude: 39.116023, longitude: 117.021196),
                SeedNodeDefinition(name: "天津·三岔河口", emoji: "🌉", description: "海河与运河交汇", distanceFromStart: 159000, latitude: 39.156076, longitude: 117.191334),
                SeedNodeDefinition(name: "沧州·铁狮子", emoji: "🦁", description: "镇海吼，沧州铁狮", distanceFromStart: 278000, latitude: 38.305655, longitude: 116.785883),
                SeedNodeDefinition(name: "吴桥·杂技大世界", emoji: "🎪", description: "杂技之乡，运河驿站", distanceFromStart: 376000, latitude: 37.625934, longitude: 116.390960),
                SeedNodeDefinition(name: "德州·四女寺", emoji: "🏯", description: "运河水利枢纽，四女祠", distanceFromStart: 399000, latitude: 37.460769, longitude: 116.305784),
                SeedNodeDefinition(name: "临清·运河钞关", emoji: "🏮", description: "明清运河税收重镇", distanceFromStart: 502000, latitude: 36.835313, longitude: 115.710853),
                SeedNodeDefinition(name: "聊城·光岳楼", emoji: "🏯", description: "运河古城，江北水城", distanceFromStart: 559000, latitude: 36.455057, longitude: 115.980648),
                SeedNodeDefinition(name: "济宁·太白楼", emoji: "🏯", description: "李白醉酒处，运河之都", distanceFromStart: 710000, latitude: 35.414553, longitude: 116.590292),
                SeedNodeDefinition(name: "微山湖", emoji: "🦆", description: "京杭大运河最大蓄水湖", distanceFromStart: 804000, latitude: 34.869314, longitude: 117.155897),
                SeedNodeDefinition(name: "徐州·云龙湖", emoji: "🏞️", description: "彭城明珠，运河枢纽", distanceFromStart: 884000, latitude: 34.258796, longitude: 117.180790),
                SeedNodeDefinition(name: "宿迁·皂河古镇", emoji: "🏯", description: "运河古镇，乾隆行宫", distanceFromStart: 992000, latitude: 34.118794, longitude: 118.165700),
                SeedNodeDefinition(name: "淮安·清江浦", emoji: "🛶", description: "漕运之都，运河之都", distanceFromStart: 1108000, latitude: 33.593613, longitude: 119.025473),
                SeedNodeDefinition(name: "高邮·盂城驿", emoji: "🏯", description: "全国保存最好的古代驿站", distanceFromStart: 1225000, latitude: 32.778215, longitude: 119.445475),
                SeedNodeDefinition(name: "扬州·瘦西湖", emoji: "🌸", description: "烟花三月，园林胜景", distanceFromStart: 1271000, latitude: 32.425304, longitude: 119.4408490),
                SeedNodeDefinition(name: "镇江·金山寺", emoji: "⛰️", description: "水漫金山，江天一览", distanceFromStart: 1298000, latitude: 32.223125, longitude: 119.420462),
                SeedNodeDefinition(name: "常州·青果巷", emoji: "🏘️", description: "江南名巷，运河人家", distanceFromStart: 1381000, latitude: 31.777905, longitude: 119.954700),
                SeedNodeDefinition(name: "无锡·清名桥", emoji: "🌉", description: "古运河上的石拱桥", distanceFromStart: 1429000, latitude: 31.558091, longitude: 120.299593),
                SeedNodeDefinition(name: "苏州·平江路", emoji: "🌉", description: "水陆并行，河街相邻", distanceFromStart: 1478000, latitude: 31.312834, longitude: 120.629183),
                SeedNodeDefinition(name: "吴江·同里古镇", emoji: "🏯", description: "小桥流水，枕水人家", distanceFromStart: 1502000, latitude: 31.142911, longitude: 120.724335),
                SeedNodeDefinition(name: "嘉兴·月河街", emoji: "🏮", description: "运河穿城，月河古街", distanceFromStart: 1552000, latitude: 30.767713, longitude: 120.759322),
                SeedNodeDefinition(name: "桐乡·乌镇", emoji: "🏯", description: "江南水乡，枕河古镇", distanceFromStart: 1582000, latitude: 30.742741, longitude: 120.489429),
                SeedNodeDefinition(name: "杭州·拱宸桥", emoji: "🌉", description: "大运河南端地标", distanceFromStart: 1651000, latitude: 30.31836, longitude: 120.13936),
                SeedNodeDefinition(name: "杭州·西湖", emoji: "🏁", description: "终点，人间天堂", distanceFromStart: 1660000, latitude: 30.246255, longitude: 120.144302),
            ]
        ),
        SeedRouteDefinition(
            name: "318川藏线",
            summary: "从成都沿 318 国道西行至拉萨，横跨横断山脉与青藏高原，中国人的景观大道。",
            emoji: "🚵",
            totalDistance: 2140000,
            difficulty: .hard,
            nodes: [
                SeedNodeDefinition(name: "成都·天府广场", emoji: "🐼", description: "川藏线起点，天府之国", distanceFromStart: 0, latitude: 30.657578, longitude: 104.067506),
                SeedNodeDefinition(name: "雅安·碧峰峡", emoji: "🐼", description: "熊猫故乡，雨城雅安", distanceFromStart: 162000, latitude: 30.067330, longitude: 103.011857),
                SeedNodeDefinition(name: "二郎山隧道", emoji: "⛰️", description: "翻越二郎山，川藏第一险", distanceFromStart: 261000, latitude: 29.877296, longitude: 102.271561),
                SeedNodeDefinition(name: "泸定桥", emoji: "🌉", description: "大渡河铁索桥，泸定桥", distanceFromStart: 268000, latitude: 29.912294, longitude: 102.236564),
                SeedNodeDefinition(name: "康定·跑马山", emoji: "🎶", description: "情歌之城，跑马溜溜", distanceFromStart: 309000, latitude: 30.047174, longitude: 101.961513),
                SeedNodeDefinition(name: "新都桥·摄影天堂", emoji: "📸", description: "光与影的世界，摄影天堂", distanceFromStart: 368000, latitude: 30.062280, longitude: 101.501716),
                SeedNodeDefinition(name: "雅江", emoji: "🏔️", description: "雅砻江畔，松茸之乡", distanceFromStart: 432000, latitude: 30.027304, longitude: 101.011544),
                SeedNodeDefinition(name: "剪子弯山", emoji: "☁️", description: "天路十八弯，云端公路", distanceFromStart: 462000, latitude: 29.977254, longitude: 100.781349),
                SeedNodeDefinition(name: "理塘·天空之城", emoji: "🏙️", description: "世界高城，海拔 4014 米", distanceFromStart: 528000, latitude: 29.993005, longitude: 100.271758),
                SeedNodeDefinition(name: "毛垭大草原", emoji: "🌾", description: "川西最美草原，海子山", distanceFromStart: 579000, latitude: 30.177107, longitude: 99.941040),
                SeedNodeDefinition(name: "巴塘·措普沟", emoji: "🌈", description: "隐世秘境，高原湖泊", distanceFromStart: 666000, latitude: 30.387331, longitude: 99.311098),
                SeedNodeDefinition(name: "金沙江大桥", emoji: "🌉", description: "川藏分界，金沙江畔", distanceFromStart: 763000, latitude: 29.777375, longitude: 99.050953),
                SeedNodeDefinition(name: "芒康·盐井", emoji: "🧂", description: "千年盐田，茶马古道", distanceFromStart: 866000, latitude: 29.186814, longitude: 98.630270),
                SeedNodeDefinition(name: "觉巴山", emoji: "⛰️", description: "川藏最难翻越的山口之一", distanceFromStart: 939000, latitude: 29.677037, longitude: 98.610246),
                SeedNodeDefinition(name: "左贡·东达山", emoji: "❄️", description: "川藏南线最高垭口，海拔 5130 米", distanceFromStart: 1001000, latitude: 29.777363, longitude: 98.150521),
                SeedNodeDefinition(name: "邦达草原", emoji: "🌿", description: "邦达草原，业拉山口", distanceFromStart: 1138000, latitude: 30.307248, longitude: 97.280460),
                SeedNodeDefinition(name: "怒江七十二拐", emoji: "🌀", description: "川藏线最壮观的盘山路", distanceFromStart: 1199000, latitude: 30.047095, longitude: 97.650308),
                SeedNodeDefinition(name: "八宿·然乌湖", emoji: "🌊", description: "雪山倒映的翡翠湖", distanceFromStart: 1351000, latitude: 29.416667, longitude: 96.729167),
                SeedNodeDefinition(name: "米堆冰川", emoji: "🧊", description: "世界海拔最低的冰川", distanceFromStart: 1376000, latitude: 29.496984, longitude: 96.560133),
                SeedNodeDefinition(name: "波密·桃花沟", emoji: "🌸", description: "藏地江南，桃之夭夭", distanceFromStart: 1503000, latitude: 29.877124, longitude: 95.680779),
                SeedNodeDefinition(name: "通麦天险", emoji: "⛰️", description: "曾经的天险，如今的通途", distanceFromStart: 1566000, latitude: 30.087199, longitude: 95.261011),
                SeedNodeDefinition(name: "鲁朗林海", emoji: "🌲", description: "东方瑞士，林海云涛", distanceFromStart: 1644000, latitude: 29.717080, longitude: 94.830844),
                SeedNodeDefinition(name: "色季拉山口", emoji: "☁️", description: "远眺南迦巴瓦的观景台", distanceFromStart: 1667000, latitude: 29.637080, longitude: 94.680853),
                SeedNodeDefinition(name: "林芝·桃花村", emoji: "🌺", description: "雪域桃源，桃花盛会", distanceFromStart: 1709000, latitude: 29.577289, longitude: 94.361162),
                SeedNodeDefinition(name: "工布江达", emoji: "🏞️", description: "尼洋河畔，藏地田园", distanceFromStart: 1860000, latitude: 29.887171, longitude: 93.251237),
                SeedNodeDefinition(name: "米拉山口", emoji: "🏔️", description: "拉萨门户，海拔 5013 米", distanceFromStart: 1973000, latitude: 29.837333, longitude: 92.381170),
                SeedNodeDefinition(name: "墨竹工卡", emoji: "🏘️", description: "松赞干布故乡，温泉之乡", distanceFromStart: 2057000, latitude: 29.827141, longitude: 91.731246),
                SeedNodeDefinition(name: "拉萨·布达拉宫", emoji: "🙏", description: "终点，圣城拉萨", distanceFromStart: 2140000, latitude: 29.654295, longitude: 91.118561),
            ]
        ),
    ]

    // MARK: - 长线路章节

    /// 章节切分规格：从父线路 `nodes[startIndex...endIndex]` 派生一条章节线路。
    private struct ChapterSpec {
        let parent: String
        /// 章节序号（从 1 开始）与总章数
        let index: Int
        let count: Int
        /// 章节起止简称，用于生成线路名
        let title: String
        let startIndex: Int
        let endIndex: Int
        let difficulty: RouteDifficulty
        let summary: String
    }

    /// 超长线路章节化：1148–2140 km 的线路按 6000 步/天折算需要 9–17 个月，
    /// 用户几乎不可能看到终点，也长期收不到节点反馈。
    /// 这里把三条长线路按节点切成 4–7 章，每章 150–430 km（约 1.5–3 个月可完成），
    /// 可单独选择、单独庆祝完成。
    ///
    /// 坐标零风险：章节节点直接复用父线路的原始定义（同名节点在导入时也是同一个 RouteNode），
    /// 不新增任何坐标，因此不会出现"章节与父线路在同一地点有两个不同位置"的问题。
    private static let chapterSpecs: [ChapterSpec] = [
        // 河西走廊 1148 km → 4 章（248 / 311 / 272 / 317 km）
        ChapterSpec(parent: "河西走廊·丝路古道", index: 1, count: 4, title: "兰州→武威",
                    startIndex: 0, endIndex: 4, difficulty: .moderate,
                    summary: "从兰州黄河铁桥出发，翻过乌鞘岭进入河西走廊东端，抵达武威雷台汉墓。"),
        ChapterSpec(parent: "河西走廊·丝路古道", index: 2, count: 4, title: "武威→张掖",
                    startIndex: 4, endIndex: 8, difficulty: .moderate,
                    summary: "沿祁连山北麓西行，经永昌骊靬古城、山丹军马场，到张掖七彩丹霞与大佛寺。"),
        ChapterSpec(parent: "河西走廊·丝路古道", index: 3, count: 4, title: "张掖→玉门",
                    startIndex: 8, endIndex: 12, difficulty: .moderate,
                    summary: "过高台、酒泉鼓楼，抵达嘉峪关天下雄关，河西走廊最雄壮的关隘段落。"),
        ChapterSpec(parent: "河西走廊·丝路古道", index: 4, count: 4, title: "玉门→敦煌",
                    startIndex: 12, endIndex: 17, difficulty: .moderate,
                    summary: "经瓜州榆林窟、锁阳城，终点到敦煌鸣沙山月牙泉与莫高窟。"),

        // 京杭大运河 1660 km → 6 章（159 / 343 / 382 / 387 / 207 / 182 km）
        ChapterSpec(parent: "京杭大运河", index: 1, count: 6, title: "北京→天津",
                    startIndex: 0, endIndex: 3, difficulty: .moderate,
                    summary: "从什刹海出发，经通州大运河公园、杨柳青，抵达天津三岔河口。"),
        ChapterSpec(parent: "京杭大运河", index: 2, count: 6, title: "天津→临清",
                    startIndex: 3, endIndex: 7, difficulty: .moderate,
                    summary: "由三岔河口南下，过沧州铁狮子、吴桥杂技大世界、德州四女寺，到临清运河钞关。"),
        ChapterSpec(parent: "京杭大运河", index: 3, count: 6, title: "临清→徐州",
                    startIndex: 7, endIndex: 11, difficulty: .moderate,
                    summary: "经聊城光岳楼、济宁太白楼与微山湖，进入江苏抵达徐州云龙湖。"),
        ChapterSpec(parent: "京杭大运河", index: 4, count: 6, title: "徐州→扬州",
                    startIndex: 11, endIndex: 15, difficulty: .moderate,
                    summary: "沿中运河与里运河南下，过宿迁皂河古镇、淮安清江浦、高邮盂城驿，到扬州瘦西湖。"),
        ChapterSpec(parent: "京杭大运河", index: 5, count: 6, title: "扬州→苏州",
                    startIndex: 15, endIndex: 19, difficulty: .moderate,
                    summary: "从瘦西湖经镇江金山寺、常州青果巷、无锡清名桥，抵达苏州平江路。"),
        ChapterSpec(parent: "京杭大运河", index: 6, count: 6, title: "苏州→杭州",
                    startIndex: 19, endIndex: 24, difficulty: .moderate,
                    summary: "经吴江同里、嘉兴月河街、桐乡乌镇，终点到杭州拱宸桥与西湖。"),

        // 318 川藏线 2140 km → 7 章（309 / 219 / 338 / 333 / 304 / 206 / 431 km）
        ChapterSpec(parent: "318川藏线", index: 1, count: 7, title: "成都→康定",
                    startIndex: 0, endIndex: 4, difficulty: .moderate,
                    summary: "从成都天府广场出发，经雅安碧峰峡、二郎山隧道、泸定桥，抵达康定跑马山。"),
        ChapterSpec(parent: "318川藏线", index: 2, count: 7, title: "康定→理塘",
                    startIndex: 4, endIndex: 8, difficulty: .moderate,
                    summary: "翻折多山、过新都桥摄影天堂，经雅江与剪子弯山，抵达理塘天空之城。"),
        ChapterSpec(parent: "318川藏线", index: 3, count: 7, title: "理塘→芒康",
                    startIndex: 8, endIndex: 12, difficulty: .moderate,
                    summary: "穿毛垭大草原，过巴塘措普沟、金沙江大桥，进入西藏抵达芒康盐井。"),
        ChapterSpec(parent: "318川藏线", index: 4, count: 7, title: "芒康→怒江七十二拐",
                    startIndex: 12, endIndex: 16, difficulty: .moderate,
                    summary: "翻觉巴山、东达山与邦达草原，抵达著名的怒江七十二拐。"),
        ChapterSpec(parent: "318川藏线", index: 5, count: 7, title: "怒江七十二拐→波密",
                    startIndex: 16, endIndex: 19, difficulty: .moderate,
                    summary: "下七十二拐经八宿然乌湖、米堆冰川，抵达波密桃花沟。"),
        ChapterSpec(parent: "318川藏线", index: 6, count: 7, title: "波密→林芝",
                    startIndex: 19, endIndex: 23, difficulty: .moderate,
                    summary: "过通麦天险、鲁朗林海与色季拉山口，抵达林芝桃花村。"),
        ChapterSpec(parent: "318川藏线", index: 7, count: 7, title: "林芝→拉萨",
                    startIndex: 23, endIndex: 27, difficulty: .hard,
                    summary: "沿尼洋河西行，经工布江达、米拉山口、墨竹工卡，终点拉萨布达拉宫。"),
    ]

    /// 由章节规格派生章节线路。父线路找不到或索引越界时返回 nil（静态数据写错也不会崩溃）。
    private static var chapterRoutes: [SeedRouteDefinition] {
        chapterSpecs.compactMap { spec in
            guard let parent = baseRoutes.first(where: { $0.name == spec.parent }),
                  parent.nodes.indices.contains(spec.startIndex),
                  parent.nodes.indices.contains(spec.endIndex),
                  spec.startIndex < spec.endIndex else {
                return nil
            }
            let baseDistance = parent.nodes[spec.startIndex].distanceFromStart
            let slice = Array(parent.nodes[spec.startIndex...spec.endIndex])
            let nodes = slice.map { node in
                SeedNodeDefinition(
                    name: node.name,
                    emoji: node.emoji,
                    description: node.description,
                    distanceFromStart: node.distanceFromStart - baseDistance,
                    latitude: node.latitude,
                    longitude: node.longitude
                )
            }
            guard let last = nodes.last else { return nil }
            return SeedRouteDefinition(
                name: "\(spec.parent)·第\(spec.index)/\(spec.count)章 \(spec.title)",
                summary: spec.summary,
                emoji: parent.emoji,
                totalDistance: last.distanceFromStart,
                difficulty: spec.difficulty,
                nodes: nodes,
                chapterInfo: RouteChapterInfo(parentName: spec.parent, index: spec.index, count: spec.count)
            )
        }
    }
}
