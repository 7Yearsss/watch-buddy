import Foundation

/// What it says to itself (docs/design/28): a few words now and then, never advice and never a number. Short, so a
/// line is read in a glance and its voice (iOS/World/Babble.swift) is over in a second.
enum Murmurs {
    /// How long a line stays up (seconds): a beat to read it, a bit more for the longer ones.
    static func duration(_ text: String) -> Double { min(4.2, 1.8 + Double(text.count) * 0.14) }

    static func hungry() -> String {
        [String(localized: "肚子咕咕叫…"), String(localized: "有点饿了"), String(localized: "想吃点什么")].randomElement()!
    }

    static func lonely() -> String {
        [String(localized: "陪陪我嘛"), String(localized: "有点闷闷的"), String(localized: "想你了")].randomElement()!
    }

    static func grubby() -> String {
        [String(localized: "想洗个澡"), String(localized: "身上痒痒的")].randomElement()!
    }

    /// A cup of water with you.
    static func drink() -> String {
        [String(localized: "咕嘟咕嘟"), String(localized: "好喝！"), String(localized: "一起喝真好")].randomElement()!
    }

    static func touched() -> String {
        [String(localized: "嘿嘿"), String(localized: "再摸摸"), String(localized: "好痒"), String(localized: "喜欢")].randomElement()!
    }

    /// A visitor, when the pet comes over to say hello.
    static func visitor() -> String {
        [String(localized: "你好呀"), String(localized: "这里真舒服"), String(localized: "谢谢招待"),
         String(localized: "我还会再来"), String(localized: "好香呀"), String(localized: "嗅嗅…")].randomElement()!
    }

    /// Now and then, by the hour and the weather.
    static func idle(hour: Int, raining: Bool) -> String {
        if raining { return [String(localized: "下雨啦"), String(localized: "雨声好好听"), String(localized: "有点湿…")].randomElement()! }
        if hour >= 22 || hour < 5 { return [String(localized: "好困…"), String(localized: "该睡觉了吧"), String(localized: "哈啊～")].randomElement()! }
        if hour < 10 { return [String(localized: "早呀"), String(localized: "今天去哪走走？"), String(localized: "伸个懒腰")].randomElement()! }
        return [
            String(localized: "今天天气不错"), String(localized: "嗯嗯"), String(localized: "那边有什么呢"),
            String(localized: "想出去逛逛"), String(localized: "好舒服"), String(localized: "哼哼～"),
        ].randomElement()!
    }
}
