import SwiftUI

/// The pet's morning words, kept a day at a time: what it said first thing, turned into pages of a diary on the
/// keepsakes page (newest first). They live on the phone, like the postcards.
struct DiaryEntry: Codable, Identifiable, Equatable {
    let date: String
    let text: String
    var id: String { date }
}

enum Diary {
    static let key = "diary"
    private static let limit = 60

    static func all(_ raw: String) -> [DiaryEntry] {
        (try? JSONDecoder().decode([DiaryEntry].self, from: Data(raw.utf8))) ?? []
    }

    /// One page a day: a morning asked again writes over its own date, not a new page.
    static func add(date: String, text: String) {
        var entries = all(UserDefaults.standard.string(forKey: key) ?? "").filter { $0.date != date }
        entries.insert(DiaryEntry(date: date, text: text), at: 0)
        entries.sort { $0.date > $1.date }
        guard let data = try? JSONEncoder().encode(Array(entries.prefix(limit))), let raw = String(data: data, encoding: .utf8) else { return }
        UserDefaults.standard.set(raw, forKey: key)
    }
}

/// The last few days of its words, as notes on the paper.
struct DiaryShelf: View {
    @AppStorage(Diary.key) private var raw = ""

    var body: some View {
        let entries = Diary.all(raw)
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "日记")
                VStack(spacing: 10) {
                    ForEach(entries.prefix(7)) { entry in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(LettersSection.monthDay(entry.date))
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Paper.soft)
                                .frame(width: 44, alignment: .leading)
                            Text(entry.text)
                                .font(.system(.subheadline, design: .serif))
                                .lineSpacing(4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .paperCard(padding: 12)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}
