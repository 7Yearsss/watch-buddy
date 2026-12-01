import PulselingKit
import SwiftUI
import UIKit

/// 设置: the four notification switches, Health access, and — far from everything else — deleting all data.
struct SettingsScreen: View {
    @Bindable var model: AppModel
    let check: CheckModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("notify.morning") private var morning = true
    @AppStorage("notify.boss") private var boss = true
    @AppStorage("notify.letter") private var letter = true
    @AppStorage("notify.friends") private var friends = true
    @AppStorage(BedtimeNudge.enabledKey) private var bedtime = true
    @AppStorage(Sound.enabledKey) private var sound = true
    @AppStorage(SkyReader.enabledKey) private var sky = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("早上开奖", isOn: $morning)
                    Toggle("周 Boss 来了", isOn: $boss)
                    Toggle("来信", isOn: $letter)
                    Toggle("好友切磋", isOn: $friends)
                    Toggle("睡前", isOn: $bedtime)
                        .onChange(of: bedtime) { _, on in
                            if on, let v = model.view { Task { await BedtimeNudge.update(v) } } else { BedtimeNudge.cancel() }
                        }
                } header: {
                    Text("通知")
                }

                Section {
                    Toggle(isOn: $sound) { Label("音效", systemImage: "speaker.wave.2") }
                    Toggle(isOn: $sky) { Label("真实天气", systemImage: "cloud.sun") }
                        .onChange(of: sky) { _, on in if on { SkyReader.shared.requestAccess() } }
                }

                Section("健康数据") {
                    Button("在「健康」App 里管理权限") {
                        if let url = URL(string: "x-apple-health://") { UIApplication.shared.open(url) }
                    }
                }

                #if DEBUG
                if !model.demo {
                    Section("开发") {
                        NavigationLink("S2 检查（HealthKit、唤醒、推送）") { CheckView(model: check) }
                    }
                }
                #endif

                Section {
                    Button("删除全部数据", role: .destructive) { confirmDelete = true }
                        .disabled(model.busy == "delete")
                } footer: {
                    Text("服务器上你的账号、存档和上传过的每一行都会删除，不能恢复。手机上的健康数据不受影响。")
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .confirmationDialog("删除全部数据？", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("删除，不能恢复", role: .destructive) { Task { await model.deleteEverything() } }
            } message: {
                Text("宠物和图鉴会一起消失。")
            }
        }
    }
}
