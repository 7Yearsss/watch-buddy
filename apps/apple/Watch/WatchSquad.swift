import PulselingKit
import SwiftUI

/// The squad's big boss on the wrist: the boss, the squad's HP bar going down, the three of you (a ring if they've
/// been in today), and your own hits this week as seven small bars. The chest is taken on the phone.
struct WatchSquadPage: View {
    let squad: SquadView

    var body: some View {
        if let s = squad.squad {
            VStack(spacing: 6) {
                ZStack(alignment: .bottom) {
                    PetFigure(look: .wild(id: s.bossSpecies, caught: true), size: 64)
                        .scaleEffect(x: -1)
                        .saturation(s.cleared ? 0 : 1)
                        .opacity(s.cleared ? 0.5 : 1)
                    if s.cleared {
                        Image(systemName: "gift.fill").font(.title3).foregroundStyle(.yellow)
                            .symbolEffect(.bounce, options: .repeating.speed(0.5))
                    }
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.18))
                        Capsule().fill(Color(red: 1, green: 0.42, blue: 0.38))
                            .frame(width: g.size.width * (1 - Double(s.damage) / Double(max(1, s.hp))))
                    }
                }
                .frame(height: 6)
                HStack(spacing: 6) {
                    ForEach(s.members, id: \.id) { m in
                        PetFigure(look: .pet(starter: m.starter, stage: m.stage, variant: m.variant, shiny: false), size: 26)
                            .frame(width: 32, height: 32)
                            .background(.white.opacity(0.1), in: .circle)
                            .overlay(Circle().stroke(m.inToday ? Color.green : .clear, lineWidth: 2))
                    }
                }
                HStack(alignment: .bottom, spacing: 4) {
                    let top = Double(max(1, s.mine.max() ?? 1))
                    ForEach(Array(s.mine.enumerated()), id: \.offset) { _, hit in
                        Capsule().fill(hit > 0 ? Color.blue : .white.opacity(0.15))
                            .frame(width: 6, height: max(3, 16 * Double(hit) / top))
                    }
                }
                .frame(height: 16)
            }
            .padding(.horizontal, 8)
            .navigationTitle(Text(s.bossName))
            .containerBackground(Palette.type(s.bossType).opacity(0.3).gradient, for: .tabView)
        }
    }
}
