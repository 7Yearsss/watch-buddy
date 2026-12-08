import PulselingKit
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

/// What it remembers (docs/design/43 §4): its profile of you, then the notes, each one on the paper. Tap one to
/// correct it, ✕ to take it back, "+" to tell it something yourself; "全部忘掉" clears it all, the conversation too.
/// Kept on the server, shown here for everyone who talks to it.
struct RememberShelf: View {
    @Bindable var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editing: TalkNote?
    @State private var adding = false
    @State private var draft = ""
    @State private var profileShown = false
    @State private var forgetAsked = false

    private var shown: Bool {
        model.view?.aiOk == true || !model.talkNotes.isEmpty || model.talkProfile != nil
    }

    var body: some View {
        Group {
            if shown {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "它记得", trailing: model.talkNotes.isEmpty ? nil : "\(model.talkNotes.count)")
                    VStack(spacing: 10) {
                        profileCard
                        ForEach(model.talkNotes) { note in
                            row(note).transition(.opacity.combined(with: .scale(scale: 0.96)))
                        }
                    }
                    .animation(reduceMotion ? nil : Motion.base, value: model.talkNotes)
                    .animation(reduceMotion ? nil : Motion.base, value: model.talkProfile)
                    HStack {
                        Button {
                            draft = ""
                            adding = true
                        } label: {
                            Label("让它记住", systemImage: "plus").font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(PressScale())
                        Spacer()
                        if !model.talkNotes.isEmpty || model.talkProfile != nil {
                            Button("全部忘掉", role: .destructive) { forgetAsked = true }
                                .font(.subheadline)
                                .foregroundStyle(.red)
                                .buttonStyle(PressScale())
                        }
                    }
                    .padding(.horizontal, 4)
                }
            }
        }
        .task(id: model.view?.aiOk) { await model.loadTalkNotes() }
        .alert("让它记住", isPresented: $adding) {
            TextField("", text: $draft).onChange(of: draft) { _, v in if v.count > 30 { draft = String(v.prefix(30)) } }
            Button("取消", role: .cancel) {}
            Button("好") {
                let text = draft
                Task { await model.remember(text) }
            }
        }
        .alert("改", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("", text: $draft).onChange(of: draft) { _, v in if v.count > 30 { draft = String(v.prefix(30)) } }
            Button("取消", role: .cancel) {}
            Button("好") {
                guard let note = editing else { return }
                let text = draft
                Task { await model.correct(note, to: text) }
            }
        }
        .confirmationDialog("全部忘掉？", isPresented: $forgetAsked, titleVisibility: .visible) {
            Button("全部忘掉", role: .destructive) {
                JournalSound.paper()
                Task { await model.forgetEverything() }
            }
            Button("取消", role: .cancel) {}
        }
        .sheet(isPresented: $profileShown) {
            ProfileEditor(text: model.talkProfile?.text ?? "") { text in
                Task { await model.writeProfile(text) }
            }
        }
    }

    /// Its few lines about you, always first; tap to write them yourself.
    private var profileCard: some View {
        Button {
            profileShown = true
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "person.text.rectangle").font(.caption)
                    Text("关于你").font(.caption.weight(.semibold))
                    Spacer()
                    Image(systemName: "pencil").font(.caption)
                }
                .foregroundStyle(Paper.soft)
                Text(model.talkProfile?.text ?? "—")
                    .font(.system(.subheadline, design: .serif))
                    .lineSpacing(4)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .foregroundStyle(.primary)
        .paperCard(padding: 12)
    }

    private func row(_ note: TalkNote) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button {
                draft = note.text
                editing = note
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: Self.icon(note.kind)).font(.caption).foregroundStyle(Paper.soft)
                        .frame(width: 16)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(note.text)
                            .font(.system(.subheadline, design: .serif))
                            .lineSpacing(4)
                            .multilineTextAlignment(.leading)
                        HStack(spacing: 6) {
                            Text(Self.word(note.kind))
                            if let until = note.until { Text("到 \(LettersSection.monthDay(until))") }
                        }
                        .font(.caption2)
                        .foregroundStyle(Paper.soft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .foregroundStyle(.primary)
            Button {
                JournalSound.paper()
                Task { await model.forget(note) }
            } label: {
                Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(Paper.soft).frame(width: 28, height: 28)
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(Text("忘掉"))
        }
        .paperCard(padding: 12)
    }

    static func icon(_ kind: String) -> String {
        switch kind {
        case "like": "heart.fill"
        case "goal": "flag.fill"
        case "plan": "calendar"
        case "event": "clock.fill"
        default: "pin.fill"
        }
    }

    static func word(_ kind: String) -> LocalizedStringKey {
        switch kind {
        case "like": "喜欢"
        case "goal": "目标"
        case "plan": "计划"
        case "event": "事件"
        default: "记得"
        }
    }
}

/// Writing its profile of you yourself: up to 300 characters; emptied, it goes back to writing its own.
private struct ProfileEditor: View {
    @State var text: String
    let save: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            TextField("", text: $text, axis: .vertical)
                .font(.system(.body, design: .serif))
                .lineSpacing(4)
                .focused($focused)
                .onChange(of: text) { _, v in if v.count > 300 { text = String(v.prefix(300)) } }
                .padding(16)
                .frame(maxHeight: .infinity, alignment: .top)
                .navigationTitle("关于你")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") {
                            save(text)
                            dismiss()
                        }
                    }
                    ToolbarItem(placement: .bottomBar) {
                        Text(verbatim: "\(text.count)/300").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .onAppear { focused = true }
    }
}
