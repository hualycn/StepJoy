//
//  DailyQuote.swift
//  StepJoy
//
//  职责：首页标题的「经典励志语录」语料 + 每日选取逻辑。
//  依赖：Foundation（用 UserDefaults 记住"今天选中了哪一条"）。
//  被谁使用：HomeTab（今天没有别的状态可讲时的收尾标题）、单元测试。
//
//  口径：
//  - 每天随机换一条，**同一天内恒定不变**：标题会随步数同步频繁重算，
//    如果每次重算都随机，句子会来回跳；
//  - 不会连续两天重复同一条；
//  - 语料全部是公版古籍 / 民间谚语，长度 ≤ `maxLength`，保证在首页标题的
//    20pt 粗体、两行以内排得下（更长时由 HomeTab 折行 + 轻微缩小兜底）。
//

import Foundation

enum DailyQuote {
    /// 语录库（括号内为出处，仅注释说明）。
    static let all: [String] = [
        "千里之行，始于足下",              // 《老子》
        "不积跬步，无以至千里",            // 《荀子·劝学》
        "锲而不舍，金石可镂",              // 《荀子·劝学》
        "行百里者半九十",                  // 《战国策》
        "路虽远，行则将至",                // 《荀子》化用
        "日拱一卒，功不唐捐",              // 胡适
        "慎终如始，则无败事",              // 《老子》
        "行远自迩，登高自卑",              // 《礼记》
        "积土成山，风雨兴焉",              // 《荀子·劝学》
        "水滴石穿，绳锯木断",              // 《鹤林玉露》
        "志不立，天下无可成之事",          // 王阳明
        "功崇惟志，业广惟勤",              // 《尚书》
        "跬步不休，跛鳖千里",              // 《荀子·修身》
        "路漫漫其修远兮，吾将上下而求索",   // 屈原《离骚》
    ]

    /// 单条语录长度上限（字）。
    ///
    /// 首页标题的可用宽度约为「屏宽 − 32（页面左右边距）− 40（菜单按钮）− 8（间距）」，
    /// 393pt 机型上约 313pt；20pt 粗体中文一行约 15 字、两行约 30 字。
    /// 取 16 留出余量：最长的一条（15 字）刚好一行半，折两行也不会挤版式。
    static let maxLength = 16

    /// UserDefaults 键：记录当天日期与当天选中的语录下标。
    static let dayKey = "homeDailyQuote.day"
    static let indexKey = "homeDailyQuote.index"

    /// 取今天的语录：同一天恒定，跨天随机换一条（不与前一天重复）。
    /// - Parameters:
    ///   - day: 目标日期（默认今天）。
    ///   - store: 记录当天选中项的存储；测试可注入独立 suite，避免污染真实偏好。
    ///   - calendar: 判定"同一天"所用的日历。
    ///   - randomIndex: 生成 [0, count) 随机下标的闭包；测试可注入固定值。
    static func quote(
        for day: Date = .now,
        store: UserDefaults = .standard,
        calendar: Calendar = .current,
        randomIndex: (Int) -> Int = { Int.random(in: 0..<$0) }
    ) -> String {
        guard !all.isEmpty else { return "" }
        let today = calendar.startOfDay(for: day)
        let storedDay = store.object(forKey: dayKey) as? Date
        let storedIndex = store.object(forKey: indexKey) as? Int

        // 今天已经选过了：沿用同一条，保证同一天内不跳字。
        if let storedDay, calendar.isDate(storedDay, inSameDayAs: today),
           let storedIndex, all.indices.contains(storedIndex) {
            return all[storedIndex]
        }

        var index = min(max(randomIndex(all.count), 0), all.count - 1)
        if all.count > 1, let storedIndex, storedIndex == index {
            // 随到的和上一条相同就顺延一位，避免连续两天看到同一句。
            index = (index + 1) % all.count
        }
        store.set(today, forKey: dayKey)
        store.set(index, forKey: indexKey)
        return all[index]
    }
}
