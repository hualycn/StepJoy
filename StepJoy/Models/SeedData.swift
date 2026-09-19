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
}

struct SeedRouteDefinition {
    let name: String
    let summary: String
    let emoji: String
    let totalDistance: Double
    let difficulty: RouteDifficulty
    let nodes: [SeedNodeDefinition]
}

enum SeedData {
    // 15 条内置线路：轻松 5 条（1 个月内）/ 适中 7 条（1–3 个月）/ 挑战 3 条（3 个月以上）。
    // 里程为官方/公开报道的全程长度；节点距离为沿公路/运河/徒步线的近似里程。
    static let routes: [SeedRouteDefinition] = [
        // MARK: 轻松（约 1 周–3 周）
        SeedRouteDefinition(
            name: "徽杭古道",
            summary: "重走千年徽商出山路，从安徽绩溪到浙江临安，翻越江南第一关与蓝天凹，古道石阶串联云海山色，新手入门首选。",
            emoji: "🥾",
            totalDistance: 20000,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "伏岭镇·江南村", emoji: "🌾", description: "旅程起点，徽商古道由此入山", distanceFromStart: 0),
                SeedNodeDefinition(name: "江南第一关", emoji: "🏯", description: "古道最险要处，明代关隘雄踞崖壁", distanceFromStart: 3000),
                SeedNodeDefinition(name: "施茶亭", emoji: "🍵", description: "古道上的古茶亭，行旅歇脚处", distanceFromStart: 6000),
                SeedNodeDefinition(name: "黄茅培", emoji: "🏡", description: "半山小村，徽派老屋错落", distanceFromStart: 8000),
                SeedNodeDefinition(name: "下雪堂", emoji: "❄️", description: "山坳里的一站，冬季常积雪", distanceFromStart: 11000),
                SeedNodeDefinition(name: "上雪堂", emoji: "🌲", description: "接近垭口的清幽林地", distanceFromStart: 13000),
                SeedNodeDefinition(name: "蓝天凹", emoji: "⛰️", description: "古道最高点，登顶豁然开朗", distanceFromStart: 15000),
                SeedNodeDefinition(name: "永来村", emoji: "🏁", description: "终点村落，跨入浙江临安", distanceFromStart: 20000),
            ]
        ),
        SeedRouteDefinition(
            name: "漓江精华",
            summary: "沿漓江右岸行走，杨堤至兴坪，九马画山、黄布倒影一路相伴，尽览桂林山水甲天下。",
            emoji: "🌄",
            totalDistance: 20000,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "杨堤码头", emoji: "⛵", description: "漓江精华段起点，渡口启程", distanceFromStart: 0),
                SeedNodeDefinition(name: "浪石村", emoji: "🏘️", description: "江畔古村，山水入画", distanceFromStart: 3000),
                SeedNodeDefinition(name: "全家洲", emoji: "🌾", description: "江心洲绿洲，田园牧歌", distanceFromStart: 7000),
                SeedNodeDefinition(name: "九马画山", emoji: "🐎", description: "崖壁天然画作，九马奔腾", distanceFromStart: 11000),
                SeedNodeDefinition(name: "黄布倒影", emoji: "📸", description: "漓江最著名的倒影拍摄点", distanceFromStart: 15000),
                SeedNodeDefinition(name: "兴坪古镇", emoji: "🏯", description: "终点古镇，20 元人民币背景地", distanceFromStart: 20000),
            ]
        ),
        SeedRouteDefinition(
            name: "虎跳峡高路",
            summary: "世界十大经典徒步线，行走哈巴雪山山腰，左观玉龙右倚哈巴，脚下金沙江咆哮奔流。",
            emoji: "⛰️",
            totalDistance: 25000,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "桥头镇", emoji: "🌉", description: "高路徒步起点，虎跳峡镇", distanceFromStart: 0),
                SeedNodeDefinition(name: "纳西雅阁", emoji: "🏡", description: "纳西人家客栈，休整第一站", distanceFromStart: 6000),
                SeedNodeDefinition(name: "二十八道拐", emoji: "🌀", description: "连续之字形爬升，苦尽甘来", distanceFromStart: 10000),
                SeedNodeDefinition(name: "茶马客栈", emoji: "☕", description: "茶马古道上的老客栈", distanceFromStart: 13000),
                SeedNodeDefinition(name: "中途客栈", emoji: "🛌", description: "半山观景台，直面雪山峡谷", distanceFromStart: 16000),
                SeedNodeDefinition(name: "中虎跳·张老师家", emoji: "🏞️", description: "下探江边的经典路段", distanceFromStart: 20000),
                SeedNodeDefinition(name: "一线天", emoji: "🌄", description: "悬崖窄道，江水触手可及", distanceFromStart: 23000),
                SeedNodeDefinition(name: "大具", emoji: "🏁", description: "出峡终点，金沙江大拐弯", distanceFromStart: 25000),
            ]
        ),
        SeedRouteDefinition(
            name: "五台山大朝台",
            summary: "徒步连穿五座台顶，朝圣华北屋脊，高山草甸与古刹经幡相映，被誉为北方徒步毕业线。",
            emoji: "🛕",
            totalDistance: 50000,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "鸿门岩", emoji: "⛩️", description: "大朝台起点，五台山门户", distanceFromStart: 0),
                SeedNodeDefinition(name: "东台·望海峰", emoji: "🌅", description: "观云海日出，望海寺矗立台顶", distanceFromStart: 4000),
                SeedNodeDefinition(name: "北台·叶斗峰", emoji: "🏔️", description: "华北屋脊，海拔 3061 米", distanceFromStart: 14000),
                SeedNodeDefinition(name: "中台·翠岩峰", emoji: "🛕", description: "演教寺驻锡，台顶开阔", distanceFromStart: 19000),
                SeedNodeDefinition(name: "西台·挂月峰", emoji: "🌙", description: "月挂峰顶，法雷寺钟声", distanceFromStart: 24000),
                SeedNodeDefinition(name: "狮子窝", emoji: "🦁", description: "林间古寺，琉璃塔下歇脚", distanceFromStart: 31000),
                SeedNodeDefinition(name: "南台·锦绣峰", emoji: "🌸", description: "台顶花海，普济寺祈福", distanceFromStart: 41000),
                SeedNodeDefinition(name: "佛母洞", emoji: "🕳️", description: "山崖洞窟，朝台必经之地", distanceFromStart: 47000),
                SeedNodeDefinition(name: "台怀镇", emoji: "🏘️", description: "终点，五台山佛国中心", distanceFromStart: 50000),
            ]
        ),
        SeedRouteDefinition(
            name: "长城徒步",
            summary: "从金山岭到司马台，行走明长城最精华的完整段落，敌楼密布，城墙蜿蜒于燕山之脊。",
            emoji: "🧱",
            totalDistance: 20000,
            difficulty: .easy,
            nodes: [
                SeedNodeDefinition(name: "金山岭·砖垛口", emoji: "🧱", description: "登上长城，明代砖垛口", distanceFromStart: 0),
                SeedNodeDefinition(name: "小金山楼", emoji: "⛩️", description: "金山岭标志性敌楼", distanceFromStart: 4000),
                SeedNodeDefinition(name: "大金山楼", emoji: "🏯", description: "最高大的敌楼，视野开阔", distanceFromStart: 7000),
                SeedNodeDefinition(name: "将军楼", emoji: "🏯", description: "双层敌楼，将军驻守处", distanceFromStart: 10000),
                SeedNodeDefinition(name: "司马台·天梯", emoji: "🪜", description: "长城最险的直壁阶梯", distanceFromStart: 13000),
                SeedNodeDefinition(name: "仙女楼", emoji: "🧚", description: "险峰上的玲珑敌楼", distanceFromStart: 16000),
                SeedNodeDefinition(name: "望京楼", emoji: "🔭", description: "长城制高点，晴日可望京城", distanceFromStart: 18000),
                SeedNodeDefinition(name: "古北水镇", emoji: "🏘️", description: "终点，长城脚下的水镇", distanceFromStart: 20000),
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
                SeedNodeDefinition(name: "千岛湖镇·秀水广场", emoji: "🏙️", description: "环湖起点，湖滨城市客厅", distanceFromStart: 0),
                SeedNodeDefinition(name: "排岭半岛", emoji: "🏝️", description: "湖岸半岛，绿道入画", distanceFromStart: 18000),
                SeedNodeDefinition(name: "上江埠大桥", emoji: "🌉", description: "跨湖大桥，湖风扑面", distanceFromStart: 25000),
                SeedNodeDefinition(name: "汾口镇", emoji: "🏞️", description: "西南湖岸重镇，田园风光", distanceFromStart: 60000),
                SeedNodeDefinition(name: "姜家镇", emoji: "🏯", description: "狮城故里，水下古城故事", distanceFromStart: 85000),
                SeedNodeDefinition(name: "界首乡", emoji: "🏘️", description: "湖湾渔村，果林环绕", distanceFromStart: 105000),
                SeedNodeDefinition(name: "竹里村", emoji: "🌲", description: "森林绿道，天然氧吧", distanceFromStart: 125000),
                SeedNodeDefinition(name: "千岛湖大桥", emoji: "🌉", description: "回程跨湖大桥", distanceFromStart: 140000),
                SeedNodeDefinition(name: "千岛湖镇·秀水广场", emoji: "🏙️", description: "环湖一周，回到起点", distanceFromStart: 150000),
            ]
        ),
        SeedRouteDefinition(
            name: "长江三峡",
            summary: "从宜昌南津关溯江而上至奉节白帝城，穿越西陵、巫、瞿塘三峡，一条诗词里的山水走廊。",
            emoji: "🚢",
            totalDistance: 193000,
            difficulty: .moderate,
            nodes: [
                SeedNodeDefinition(name: "宜昌·南津关", emoji: "🏙️", description: "三峡东端门户，江出南津", distanceFromStart: 0),
                SeedNodeDefinition(name: "三峡大坝·坛子岭", emoji: "🌉", description: "世界级水利工程，高峡平湖", distanceFromStart: 25000),
                SeedNodeDefinition(name: "秭归·屈原故里", emoji: "🏯", description: "屈子故乡，楚辞发源之地", distanceFromStart: 50000),
                SeedNodeDefinition(name: "香溪", emoji: "📚", description: "昭君故里，溪水留香", distanceFromStart: 75000),
                SeedNodeDefinition(name: "巴东·神农溪", emoji: "🌊", description: "纤夫古道，峡谷溪流", distanceFromStart: 100000),
                SeedNodeDefinition(name: "巫山·神女峰", emoji: "🏔️", description: "巫峡十二峰，神女伫立", distanceFromStart: 125000),
                SeedNodeDefinition(name: "大昌古镇", emoji: "🏯", description: "三峡库区保存最完好的古镇", distanceFromStart: 150000),
                SeedNodeDefinition(name: "瞿塘峡·夔门", emoji: "🏜️", description: "夔门天下雄，十元纸币背景", distanceFromStart: 170000),
                SeedNodeDefinition(name: "白帝城", emoji: "🏯", description: "诗城托孤，刘备托孤之地", distanceFromStart: 185000),
                SeedNodeDefinition(name: "奉节", emoji: "🏁", description: "三峡终点，诗城奉节", distanceFromStart: 193000),
            ]
        ),
        SeedRouteDefinition(
            name: "呼伦贝尔草原",
            summary: "从海拉尔穿越大草原到满洲里，呼和诺尔、呼伦湖一路相伴，天苍苍野茫茫的北国风光。",
            emoji: "🐎",
            totalDistance: 200000,
            difficulty: .moderate,
            nodes: [
                SeedNodeDefinition(name: "海拉尔·成吉思汗广场", emoji: "🏙️", description: "草原门户，呼伦贝尔首府", distanceFromStart: 0),
                SeedNodeDefinition(name: "呼和诺尔湖", emoji: "🌊", description: "草原明珠，湖水如镜", distanceFromStart: 25000),
                SeedNodeDefinition(name: "巴尔虎草原", emoji: "⛺", description: "辽阔草场，牛羊成群", distanceFromStart: 50000),
                SeedNodeDefinition(name: "西乌珠尔", emoji: "🏘️", description: "草原小镇，牧民驿站", distanceFromStart: 80000),
                SeedNodeDefinition(name: "呼伦湖", emoji: "🦢", description: "北方第一大湖，候鸟天堂", distanceFromStart: 110000),
                SeedNodeDefinition(name: "扎赉诺尔·猛犸公园", emoji: "🦣", description: "猛犸象故乡，史前遗迹", distanceFromStart: 140000),
                SeedNodeDefinition(name: "满洲里·套娃广场", emoji: "🎎", description: "中俄风情，套娃地标", distanceFromStart: 170000),
                SeedNodeDefinition(name: "满洲里·国门", emoji: "🏰", description: "终点，国门巍峨", distanceFromStart: 200000),
            ]
        ),
        SeedRouteDefinition(
            name: "环太湖",
            summary: "顺时针环太湖一周，无锡、苏州、湖州、宜兴串珠成线，江南水乡与湖光绿道相映。",
            emoji: "🌊",
            totalDistance: 320000,
            difficulty: .moderate,
            nodes: [
                SeedNodeDefinition(name: "无锡·鼋头渚", emoji: "🌸", description: "太湖第一名胜，樱花胜地", distanceFromStart: 0),
                SeedNodeDefinition(name: "太湖一号公路", emoji: "🛣️", description: "沿湖景观公路，湖风拂面", distanceFromStart: 20000),
                SeedNodeDefinition(name: "苏州·西山岛", emoji: "🏝️", description: "太湖第一大岛，果茶飘香", distanceFromStart: 50000),
                SeedNodeDefinition(name: "湖州·月亮湾", emoji: "🌙", description: "南太湖地标，月亮酒店", distanceFromStart: 110000),
                SeedNodeDefinition(name: "长兴", emoji: "🍵", description: "茶乡竹海，紫笋飘香", distanceFromStart: 150000),
                SeedNodeDefinition(name: "宜兴·丁蜀", emoji: "🏺", description: "紫砂之都，陶都古韵", distanceFromStart: 190000),
                SeedNodeDefinition(name: "常州·竺山湖", emoji: "🏖️", description: "湖湾度假区，湿地公园", distanceFromStart: 230000),
                SeedNodeDefinition(name: "无锡·马山", emoji: "🏝️", description: "灵山大佛，湖滨半岛", distanceFromStart: 265000),
                SeedNodeDefinition(name: "苏州·东山岛", emoji: "🌾", description: "枇杷杨梅之乡，古村环湖", distanceFromStart: 295000),
                SeedNodeDefinition(name: "无锡·鼋头渚", emoji: "🌸", description: "环湖一周，回到起点", distanceFromStart: 320000),
            ]
        ),
        SeedRouteDefinition(
            name: "环青海湖",
            summary: "顺时针环行中国最大咸水湖，草原、花海、雪山、圣湖一路铺展，骑行者的朝圣之路。",
            emoji: "🚴",
            totalDistance: 360000,
            difficulty: .moderate,
            nodes: [
                SeedNodeDefinition(name: "西海镇", emoji: "🏘️", description: "原子城，环湖起点", distanceFromStart: 0),
                SeedNodeDefinition(name: "金沙湾", emoji: "🏜️", description: "湖畔沙漠，金色沙丘", distanceFromStart: 30000),
                SeedNodeDefinition(name: "湖东种羊场", emoji: "🐑", description: "湖东牧场，高原牧场风光", distanceFromStart: 60000),
                SeedNodeDefinition(name: "二郎剑", emoji: "🚣", description: "湖中半岛，青海湖地标", distanceFromStart: 90000),
                SeedNodeDefinition(name: "江西沟", emoji: "🌾", description: "湖畔小镇，油菜花田", distanceFromStart: 110000),
                SeedNodeDefinition(name: "黑马河", emoji: "🌄", description: "观日出胜地，湖面日出", distanceFromStart: 140000),
                SeedNodeDefinition(name: "石乃亥", emoji: "🏡", description: "湖畔村庄，经幡猎猎", distanceFromStart: 175000),
                SeedNodeDefinition(name: "鸟岛", emoji: "🦢", description: "候鸟天堂，万鸟齐飞", distanceFromStart: 200000),
                SeedNodeDefinition(name: "泉吉乡", emoji: "🌊", description: "环湖西路，湖天一色", distanceFromStart: 230000),
                SeedNodeDefinition(name: "刚察", emoji: "🏞️", description: "藏城刚察，湟鱼洄游", distanceFromStart: 260000),
                SeedNodeDefinition(name: "哈尔盖", emoji: "🛤️", description: "铁路小镇，星空观测点", distanceFromStart: 295000),
                SeedNodeDefinition(name: "甘子河", emoji: "🌿", description: "草原河谷，牧歌悠扬", distanceFromStart: 330000),
                SeedNodeDefinition(name: "西海镇", emoji: "🏘️", description: "环湖一周，回到起点", distanceFromStart: 360000),
            ]
        ),
        SeedRouteDefinition(
            name: "滇西北茶马古道",
            summary: "从大理经丽江到香格里拉，重走茶马古道，苍山洱海、古城古镇、雪山峡谷一路相随。",
            emoji: "🐫",
            totalDistance: 360000,
            difficulty: .moderate,
            nodes: [
                SeedNodeDefinition(name: "大理古城", emoji: "🏯", description: "南诏古都，风花雪月", distanceFromStart: 0),
                SeedNodeDefinition(name: "洱海·才村", emoji: "🌊", description: "洱海湖畔，白族渔村", distanceFromStart: 15000),
                SeedNodeDefinition(name: "喜洲古镇", emoji: "🏘️", description: "白族民居，稻田环绕", distanceFromStart: 40000),
                SeedNodeDefinition(name: "双廊", emoji: "📸", description: "洱海东岸，艺术家小镇", distanceFromStart: 70000),
                SeedNodeDefinition(name: "洱源温泉", emoji: "♨️", description: "温泉之乡，古道驿站", distanceFromStart: 100000),
                SeedNodeDefinition(name: "剑川·沙溪古镇", emoji: "🏯", description: "茶马古道上幸存的古集市", distanceFromStart: 130000),
                SeedNodeDefinition(name: "丽江古城", emoji: "🏮", description: "世界遗产，小桥流水", distanceFromStart: 165000),
                SeedNodeDefinition(name: "束河古镇", emoji: "🏡", description: "茶马古道重镇，清泉穿街", distanceFromStart: 195000),
                SeedNodeDefinition(name: "拉市海", emoji: "🦢", description: "高原湿地，候鸟栖居", distanceFromStart: 225000),
                SeedNodeDefinition(name: "长江第一湾", emoji: "🌉", description: "金沙江大拐弯，石鼓镇", distanceFromStart: 255000),
                SeedNodeDefinition(name: "虎跳峡镇", emoji: "⛰️", description: "峡谷入口，雪山对峙", distanceFromStart: 290000),
                SeedNodeDefinition(name: "小中甸花海", emoji: "🌸", description: "高原花海，藏式田园", distanceFromStart: 320000),
                SeedNodeDefinition(name: "香格里拉·独克宗古城", emoji: "🕌", description: "终点，月光之城", distanceFromStart: 360000),
            ]
        ),
        SeedRouteDefinition(
            name: "海南东线",
            summary: "从海口沿东海岸骑行到三亚，椰林、海湾、渔港与热带风情一路铺展，国内长途骑行的入门线。",
            emoji: "🌴",
            totalDistance: 400000,
            difficulty: .moderate,
            nodes: [
                SeedNodeDefinition(name: "海口·骑楼老街", emoji: "🏯", description: "南洋骑楼，海岛门户", distanceFromStart: 0),
                SeedNodeDefinition(name: "文昌·东郊椰林", emoji: "🥥", description: "万亩椰林，椰风海韵", distanceFromStart: 40000),
                SeedNodeDefinition(name: "琼海·博鳌", emoji: "🌊", description: "亚洲论坛，玉带滩", distanceFromStart: 85000),
                SeedNodeDefinition(name: "万宁·兴隆咖啡", emoji: "☕", description: "侨乡咖啡，热带田园", distanceFromStart: 130000),
                SeedNodeDefinition(name: "石梅湾", emoji: "🏖️", description: "一半椰林一半海，最美海湾", distanceFromStart: 170000),
                SeedNodeDefinition(name: "分界洲岛", emoji: "🏝️", description: "热带与亚热带分界", distanceFromStart: 210000),
                SeedNodeDefinition(name: "陵水·清水湾", emoji: "🌅", description: "会唱歌的沙滩", distanceFromStart: 250000),
                SeedNodeDefinition(name: "海棠湾", emoji: "🌴", description: "国家海岸，椰影婆娑", distanceFromStart: 290000),
                SeedNodeDefinition(name: "亚龙湾", emoji: "🏖️", description: "天下第一湾，白沙碧海", distanceFromStart: 330000),
                SeedNodeDefinition(name: "大东海", emoji: "🏄", description: "三亚湾畔，活力沙滩", distanceFromStart: 370000),
                SeedNodeDefinition(name: "三亚·天涯海角", emoji: "⛵", description: "终点，天之涯海之角", distanceFromStart: 400000),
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
                SeedNodeDefinition(name: "兰州·黄河铁桥", emoji: "🌉", description: "中山桥，黄河第一桥", distanceFromStart: 0),
                SeedNodeDefinition(name: "河口古镇", emoji: "🏯", description: "黄河古渡，丝路门户", distanceFromStart: 60000),
                SeedNodeDefinition(name: "天祝", emoji: "🏔️", description: "高原藏乡，乌鞘岭门户", distanceFromStart: 130000),
                SeedNodeDefinition(name: "乌鞘岭", emoji: "⛰️", description: "河西走廊东端，丝路咽喉", distanceFromStart: 200000),
                SeedNodeDefinition(name: "武威·雷台汉墓", emoji: "🐎", description: "铜奔马出土地，马踏飞燕", distanceFromStart: 280000),
                SeedNodeDefinition(name: "永昌·骊靬古城", emoji: "🏯", description: "古罗马军团传说之城", distanceFromStart: 360000),
                SeedNodeDefinition(name: "山丹军马场", emoji: "🐴", description: "亚洲最大马场，祁连山下", distanceFromStart: 430000),
                SeedNodeDefinition(name: "张掖·七彩丹霞", emoji: "🎨", description: "彩色丘陵，大地调色盘", distanceFromStart: 530000),
                SeedNodeDefinition(name: "张掖·大佛寺", emoji: "🛕", description: "西夏国寺，卧佛安详", distanceFromStart: 575000),
                SeedNodeDefinition(name: "高台", emoji: "🏘️", description: "河西粮仓，黑河绿洲", distanceFromStart: 645000),
                SeedNodeDefinition(name: "酒泉·鼓楼", emoji: "🏯", description: "肃州鼓楼，丝路重镇", distanceFromStart: 715000),
                SeedNodeDefinition(name: "嘉峪关·天下雄关", emoji: "🏯", description: "万里长城西端，天下第一雄关", distanceFromStart: 755000),
                SeedNodeDefinition(name: "玉门市", emoji: "⛏️", description: "石油之城，春风不度", distanceFromStart: 830000),
                SeedNodeDefinition(name: "瓜州·榆林窟", emoji: "🛕", description: "敦煌姊妹窟，壁画精美", distanceFromStart: 915000),
                SeedNodeDefinition(name: "锁阳城", emoji: "🏯", description: "唐代古城遗址，丝路驿站", distanceFromStart: 980000),
                SeedNodeDefinition(name: "敦煌·鸣沙山月牙泉", emoji: "🌙", description: "沙泉共生，沙漠奇观", distanceFromStart: 1060000),
                SeedNodeDefinition(name: "莫高窟", emoji: "🏛️", description: "千佛洞，世界艺术宝库", distanceFromStart: 1110000),
                SeedNodeDefinition(name: "敦煌", emoji: "🏁", description: "丝路终点，飞天故乡", distanceFromStart: 1148000),
            ]
        ),
        SeedRouteDefinition(
            name: "京杭大运河",
            summary: "从北京到杭州，沿世界最长人工运河南下，六省市、五大水系，两千年漕运文化一脉贯通。",
            emoji: "🚢",
            totalDistance: 1794000,
            difficulty: .hard,
            nodes: [
                SeedNodeDefinition(name: "北京·什刹海", emoji: "🏛️", description: "京杭大运河北端点", distanceFromStart: 0),
                SeedNodeDefinition(name: "通州·大运河公园", emoji: "🚤", description: "大运河北京段起点", distanceFromStart: 30000),
                SeedNodeDefinition(name: "天津·杨柳青", emoji: "🎡", description: "年画之乡，运河古镇", distanceFromStart: 80000),
                SeedNodeDefinition(name: "天津·三岔河口", emoji: "🌉", description: "海河与运河交汇", distanceFromStart: 150000),
                SeedNodeDefinition(name: "沧州·铁狮子", emoji: "🦁", description: "镇海吼，沧州铁狮", distanceFromStart: 250000),
                SeedNodeDefinition(name: "吴桥·杂技大世界", emoji: "🎪", description: "杂技之乡，运河驿站", distanceFromStart: 330000),
                SeedNodeDefinition(name: "德州·四女寺", emoji: "🏯", description: "运河水利枢纽，四女祠", distanceFromStart: 390000),
                SeedNodeDefinition(name: "临清·运河钞关", emoji: "🏮", description: "明清运河税收重镇", distanceFromStart: 470000),
                SeedNodeDefinition(name: "聊城·光岳楼", emoji: "🏯", description: "运河古城，江北水城", distanceFromStart: 550000),
                SeedNodeDefinition(name: "济宁·太白楼", emoji: "🏯", description: "李白醉酒处，运河之都", distanceFromStart: 600000),
                SeedNodeDefinition(name: "微山湖", emoji: "🦆", description: "京杭大运河最大蓄水湖", distanceFromStart: 680000),
                SeedNodeDefinition(name: "徐州·云龙湖", emoji: "🏞️", description: "彭城明珠，运河枢纽", distanceFromStart: 750000),
                SeedNodeDefinition(name: "宿迁·皂河古镇", emoji: "🏯", description: "运河古镇，乾隆行宫", distanceFromStart: 830000),
                SeedNodeDefinition(name: "淮安·清江浦", emoji: "🛶", description: "漕运之都，运河之都", distanceFromStart: 900000),
                SeedNodeDefinition(name: "高邮·盂城驿", emoji: "🏯", description: "全国保存最好的古代驿站", distanceFromStart: 980000),
                SeedNodeDefinition(name: "扬州·瘦西湖", emoji: "🌸", description: "烟花三月，园林胜景", distanceFromStart: 1040000),
                SeedNodeDefinition(name: "镇江·金山寺", emoji: "⛰️", description: "水漫金山，江天一览", distanceFromStart: 1100000),
                SeedNodeDefinition(name: "常州·青果巷", emoji: "🏘️", description: "江南名巷，运河人家", distanceFromStart: 1170000),
                SeedNodeDefinition(name: "无锡·清名桥", emoji: "🌉", description: "古运河上的石拱桥", distanceFromStart: 1240000),
                SeedNodeDefinition(name: "苏州·平江路", emoji: "🌉", description: "水陆并行，河街相邻", distanceFromStart: 1320000),
                SeedNodeDefinition(name: "吴江·同里古镇", emoji: "🏯", description: "小桥流水，枕水人家", distanceFromStart: 1400000),
                SeedNodeDefinition(name: "嘉兴·月河街", emoji: "🏮", description: "运河穿城，月河古街", distanceFromStart: 1480000),
                SeedNodeDefinition(name: "桐乡·乌镇", emoji: "🏯", description: "江南水乡，枕河古镇", distanceFromStart: 1560000),
                SeedNodeDefinition(name: "杭州·拱宸桥", emoji: "🌉", description: "大运河南端地标", distanceFromStart: 1650000),
                SeedNodeDefinition(name: "杭州·西湖", emoji: "🏁", description: "终点，人间天堂", distanceFromStart: 1794000),
            ]
        ),
        SeedRouteDefinition(
            name: "318川藏线",
            summary: "从成都沿 318 国道西行至拉萨，横跨横断山脉与青藏高原，中国人的景观大道。",
            emoji: "🚵",
            totalDistance: 2140000,
            difficulty: .hard,
            nodes: [
                SeedNodeDefinition(name: "成都·天府广场", emoji: "🐼", description: "川藏线起点，天府之国", distanceFromStart: 0),
                SeedNodeDefinition(name: "雅安·碧峰峡", emoji: "🐼", description: "熊猫故乡，雨城雅安", distanceFromStart: 70000),
                SeedNodeDefinition(name: "二郎山隧道", emoji: "⛰️", description: "翻越二郎山，川藏第一险", distanceFromStart: 140000),
                SeedNodeDefinition(name: "泸定桥", emoji: "🌉", description: "大渡河铁索桥，泸定桥", distanceFromStart: 190000),
                SeedNodeDefinition(name: "康定·跑马山", emoji: "🎶", description: "情歌之城，跑马溜溜", distanceFromStart: 270000),
                SeedNodeDefinition(name: "新都桥·摄影天堂", emoji: "📸", description: "光与影的世界，摄影天堂", distanceFromStart: 350000),
                SeedNodeDefinition(name: "雅江", emoji: "🏔️", description: "雅砻江畔，松茸之乡", distanceFromStart: 430000),
                SeedNodeDefinition(name: "剪子弯山", emoji: "☁️", description: "天路十八弯，云端公路", distanceFromStart: 500000),
                SeedNodeDefinition(name: "理塘·天空之城", emoji: "🏙️", description: "世界高城，海拔 4014 米", distanceFromStart: 570000),
                SeedNodeDefinition(name: "毛垭大草原", emoji: "🌾", description: "川西最美草原，海子山", distanceFromStart: 640000),
                SeedNodeDefinition(name: "巴塘·措普沟", emoji: "🌈", description: "隐世秘境，高原湖泊", distanceFromStart: 700000),
                SeedNodeDefinition(name: "金沙江大桥", emoji: "🌉", description: "川藏分界，金沙江畔", distanceFromStart: 770000),
                SeedNodeDefinition(name: "芒康·盐井", emoji: "🧂", description: "千年盐田，茶马古道", distanceFromStart: 830000),
                SeedNodeDefinition(name: "觉巴山", emoji: "⛰️", description: "川藏最难翻越的山口之一", distanceFromStart: 920000),
                SeedNodeDefinition(name: "左贡·东达山", emoji: "❄️", description: "川藏南线最高垭口，海拔 5130 米", distanceFromStart: 1000000),
                SeedNodeDefinition(name: "邦达草原", emoji: "🌿", description: "邦达草原，业拉山口", distanceFromStart: 1080000),
                SeedNodeDefinition(name: "怒江七十二拐", emoji: "🌀", description: "川藏线最壮观的盘山路", distanceFromStart: 1140000),
                SeedNodeDefinition(name: "八宿·然乌湖", emoji: "🌊", description: "雪山倒映的翡翠湖", distanceFromStart: 1220000),
                SeedNodeDefinition(name: "米堆冰川", emoji: "🧊", description: "世界海拔最低的冰川", distanceFromStart: 1320000),
                SeedNodeDefinition(name: "波密·桃花沟", emoji: "🌸", description: "藏地江南，桃之夭夭", distanceFromStart: 1400000),
                SeedNodeDefinition(name: "通麦天险", emoji: "⛰️", description: "曾经的天险，如今的通途", distanceFromStart: 1500000),
                SeedNodeDefinition(name: "鲁朗林海", emoji: "🌲", description: "东方瑞士，林海云涛", distanceFromStart: 1600000),
                SeedNodeDefinition(name: "色季拉山口", emoji: "☁️", description: "远眺南迦巴瓦的观景台", distanceFromStart: 1680000),
                SeedNodeDefinition(name: "林芝·桃花村", emoji: "🌺", description: "雪域桃源，桃花盛会", distanceFromStart: 1760000),
                SeedNodeDefinition(name: "工布江达", emoji: "🏞️", description: "尼洋河畔，藏地田园", distanceFromStart: 1880000),
                SeedNodeDefinition(name: "米拉山口", emoji: "🏔️", description: "拉萨门户，海拔 5013 米", distanceFromStart: 1960000),
                SeedNodeDefinition(name: "墨竹工卡", emoji: "🏘️", description: "松赞干布故乡，温泉之乡", distanceFromStart: 2060000),
                SeedNodeDefinition(name: "拉萨·布达拉宫", emoji: "🙏", description: "终点，圣城拉萨", distanceFromStart: 2140000),
            ]
        ),
    ]
}
