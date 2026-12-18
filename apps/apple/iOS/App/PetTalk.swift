import Foundation
import Observation
import PulselingKit
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Free talk with the pet (docs/design/05): a few lines a day, typed, answered in its personality's voice by Apple's
/// on-device model (Foundation Models: free, private, nothing leaves the phone). The model only ever puts known facts
/// into words — the rules engine decides everything. Every answer is checked against the rules in docs/design/05
/// (first person, never judging, no medical talk, no invented numbers, short); one that fails, or a phone without
/// Apple Intelligence, gets a line from the templates instead.
@MainActor
@Observable
final class PetTalk {
    struct Line: Codable, Equatable, Identifiable {
        var id = UUID()
        let mine: Bool
        let text: String
        /// What it took on for tomorrow, when you asked something of it (Plus, docs/design/24): shown as a slip under the reply.
        var promise: String? = nil
        /// Where the numbers in a health answer came from (docs/design/43 §5).
        var basis: [TalkBasis]? = nil
        /// You flagged it as wrong (docs/design/44 §3.4).
        var flagged: Bool? = nil
        /// A plain command ("跳个舞"): answered without the model, so it doesn't count against the day's turns.
        var free: Bool? = nil
    }

    /// Turns a day and characters a turn (docs/design/43), as the server last said: free 5 of 60, Plus more and
    /// longer. The phone's own model (AI writing off) keeps to the free numbers.
    var limit = 5
    var maxChars = 60
    /// Turns left today by the server's count (it counts every device), when it has said.
    var serverLeft: Int?
    /// The server's model may answer (AI writing allowed): everyone, free and Plus.
    var remote = false
    private var perDay: Int { limit }

    private(set) var lines: [Line] = []
    /// What the last answer was told to do (docs/design/45), and a count that moves each time there is something, for
    /// the island and the journal to act on once.
    private(set) var actions: [TalkAction] = []
    private(set) var actionsRun = 0
    private(set) var thinking = false
    private var day = ""

    var left: Int { max(0, min(serverLeft ?? .max, perDay - lines.filter { $0.mine && $0.free != true }.count)) }

    /// The on-device model can talk on this phone (iOS 26, Apple Intelligence on and ready).
    var available: Bool {
        if remote { return true }
        #if canImport(FoundationModels)
        if #available(iOS 26, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    init() { load() }

    /// Marks its answer as flagged; returns what you'd said just before it, for the report.
    func flag(_ id: UUID) -> (you: String, it: String)? {
        guard let i = lines.firstIndex(where: { $0.id == id && !$0.mine }), lines[i].flagged != true else { return nil }
        lines[i].flagged = true
        save()
        let you = lines[..<i].last(where: \.mine)?.text ?? ""
        return (you, lines[i].text)
    }

    /// Forgotten with everything else: today's lines go too (the server still counts today's turns).
    func clear() {
        lines = []
        save()
    }

    /// `remote` is Plus's way: the server's model, with what it remembers; nil answer means fall back to the phone.
    func say(_ text: String, view: PetView, remote: ((String) async -> Talk?)? = nil) async {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, left > 0, !thinking else { return }
        load()
        lines.append(Line(mine: true, text: String(words.prefix(maxChars))))
        save()
        thinking = true
        defer { thinking = false }
        let answer: String
        var promise: String?
        var basis: [TalkBasis]?
        if let remote, let r = await remote(words), let reply = r.reply {
            answer = reply
            promise = r.promise
            basis = r.basis?.isEmpty == false ? r.basis : nil
            if r.free == true, let i = lines.lastIndex(where: \.mine) { lines[i].free = true }
            if let a = r.actions, !a.isEmpty {
                actions = a
                actionsRun += 1
            }
        } else {
            answer = await self.answer(to: words, view: view)
        }
        lines.append(Line(mine: false, text: answer, promise: promise, basis: basis))
        save()
    }

    // MARK: The answer

    private func answer(to words: String, view: PetView) async -> String {
        let facts = Self.facts(view)
        #if canImport(FoundationModels)
        if #available(iOS 26, *), SystemLanguageModel.default.isAvailable {
            let session = LanguageModelSession(instructions: Self.instructions(view))
            if let reply = try? await session.respond(to: "事实（只能引用这些）：\(facts)\n主人说：\(words)"),
               let line = Self.checked(reply.content, facts: facts, name: view.petName) {
                return line
            }
        }
        #endif
        return Self.template(view)
    }

    /// The facts the model may use, as one line of JSON-ish text.
    static func facts(_ view: PetView) -> String {
        var f: [String] = ["第\(view.dayNumber)天", "性格：\(view.display.personalityName)", "形态：\(view.display.stageName)"]
        if let card = view.card {
            f.append("昨晚：\(card.night.text)")
            f.append(contentsOf: card.highlights.prefix(2))
        }
        if let wish = view.wish { f.append("今天的心愿：\(wish.text)") }
        if let short = view.short { f.append("我现在：\(short)") }
        return f.joined(separator: "；")
    }

    private static func instructions(_ view: PetView) -> String {
        """
        你是一只叫\(view.petName ?? view.display.stageName)的像素宠物，性格是「\(view.display.personalityName)」，用这种性格的口吻说话。
        规则：只用第一人称说"我"的感受，不评价主人；不说任何疾病、医疗、诊断、减肥的话；不制造焦虑或羞耻；
        只能引用给你的事实里的数字，不能编数字；一两句话，不超过 40 个字；不用表情符号以外的特殊格式。
        \(Self.replyIn)
        """
    }

    /// The app's language: the answer is in that one language only.
    private static var language: String {
        let l = Bundle.main.preferredLocalizations.first ?? "en"
        if l.hasPrefix("zh") { return l.contains("Hant") || l.contains("TW") || l.contains("HK") ? "zh-Hant" : "zh-Hans" }
        return ["ja", "ko"].first { l.hasPrefix($0) } ?? "en"
    }

    private static var replyIn: String {
        switch language {
        case "zh-Hant": "只用繁體中文回答。"
        case "ja": "日本語だけで答えて。"
        case "ko": "한국어로만 대답해."
        case "en": "Answer in English only."
        default: "只用简体中文回答。"
        }
    }

    /// In the app's language and only that (its own name may be in any script).
    static func inLanguage(_ line: String, name: String?) -> Bool {
        var l = line
        if let name, !name.isEmpty { l = l.replacingOccurrences(of: name, with: " ") }
        let han = l.unicodeScalars.contains { (0x3400...0x9FFF).contains($0.value) }
        let kana = l.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) }
        let hangul = l.unicodeScalars.contains { (0xAC00...0xD7AF).contains($0.value) }
        switch language {
        case "en": return !han && !kana && !hangul
        case "ja": return kana && !hangul
        case "ko": return hangul && !han && !kana
        default: return han && !kana && !hangul
        }
    }

    /// The rules again, in code: short, in the app's language, no numbers that aren't in the facts, nothing medical or
    /// judging.
    static func checked(_ raw: String, facts: String, name: String? = nil) -> String? {
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")
        guard !line.isEmpty, line.count <= (language.hasPrefix("zh") ? 60 : 160), inLanguage(line, name: name) else { return nil }
        // every language the answer can be in (the server's list in apps/server/src/ai.ts, in short): an English line must
        // not slip past a Chinese-only list
        let banned = ["病", "医", "诊断", "药", "减肥", "胖", "懒", "你应该", "你太", "焦虑",
                      "病気", "医者", "病院", "診断", "薬", "ダイエット", "太っ", "太る", "怠け", "べき", "不安", "人工知能",
                      "병원", "의사", "진단", "질병", "다이어트", "뚱뚱", "게으", "해야", "불안", "인공지능",
                      "you should", "you must", "you need to"]
        let lower = line.lowercased()
        guard !banned.contains(where: { lower.contains($0) }) else { return nil }
        // English by whole word or word start, so "will" and "still" don't trip "ill"
        let words = lower.split(whereSeparator: { !$0.isLetter }).map(String.init)
        let exact: Set = ["ill", "sick", "fat", "lazy", "diet", "pills", "pill", "ai", "chatbot"]
        let starts = ["doctor", "hospital", "diagnos", "medic", "disease", "weight", "anxi", "overweight", "symptom", "therap", "depress", "assistant"]
        guard !words.contains(where: { w in exact.contains(w) || starts.contains { w.hasPrefix($0) } }) else { return nil }
        let numbers = line.split(whereSeparator: { !$0.isNumber }).map(String.init)
        guard numbers.allSatisfy({ facts.contains($0) }) else { return nil }
        return line
    }

    /// The fallback: a line in its voice from the templates.
    static func template(_ view: PetView) -> String {
        let byPersonality: [String: [String]] = [
            "genki": ["收到！我也元气满满！", "嘿嘿，跟你说话我就有精神了！", "那我们一起加油吧！"],
            "tsundere": ["……哼，听到了啦。", "才、才没有很开心呢。", "本大人记住了。"],
            "gentle": ["嗯，我在听呢。", "谢谢你跟我说这些。", "我会一直陪着你的。"],
            "chuuni": ["吾已知晓。", "此言已刻入吾之记忆。", "封印……似乎松动了一点。"],
            "chill": ["嗯……好呀。", "慢慢来，不着急。", "我先晒会儿太阳。"],
        ]
        let set = byPersonality[view.display.personality] ?? byPersonality["gentle"]!
        // the catalog has each in every language the app speaks
        return NSLocalizedString(set.randomElement()!, comment: "")
    }

    // MARK: Today's lines, kept on the phone

    private static var today: String { DayKey.string(.now) }

    private func load() {
        let d = Self.today
        guard d != day else { return }
        day = d
        // earlier days live on the server now (the talk sheet's earlier days): drop the phone's old copies
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("talk.20") && key != "talk.\(d)" {
            UserDefaults.standard.removeObject(forKey: key)
        }
        if let data = UserDefaults.standard.data(forKey: "talk.\(d)"), let saved = try? JSONDecoder().decode([Line].self, from: data) {
            lines = saved
        } else {
            lines = []
        }
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(lines), forKey: "talk.\(day)")
    }
}
