import SwiftUI
import AppKit

struct OnboardingView: View {
    @ObservedObject var s: Settings
    var finish: () -> Void
    @State private var page = 0
    private let poses = ["wave", "point", "proud"]
    private let lights: [(Light, UnitPoint)] = [(.rakun, UnitPoint(x: 0.2, y: 1.2)), (.focus, UnitPoint(x: 1.15, y: 0.2)), (.water, UnitPoint(x: 0.85, y: 1.2))]

    var body: some View {
        ZStack {
            Color(hex: 0x07080B)
            GeometryReader { g in   // each step lights from a new direction
                if let img = LightField.image(g.size, lights[page].0, lights[page].1, seed: UInt32(page * 13)) {
                    Image(decorative: img, scale: 1).resizable().opacity(0.85).id(page).transition(.opacity)
                }
            }
            HStack(alignment: .center, spacing: 22) {
                if let cg = Frames.shared.image(poses[page]) {
                    Image(decorative: cg, scale: 2).resizable().interpolation(.high).scaledToFit()
                        .frame(width: 150, height: 170).id(page)
                        .transition(.asymmetric(insertion: .scale(scale: 0.85).combined(with: .opacity), removal: .opacity))
                }
                VStack(alignment: .leading, spacing: 10) {
                    Spacer(minLength: 0)
                    Text(L10n.t("ob.\(page + 1).title")).font(.system(size: 26, weight: .semibold)).tracking(-0.4)
                    Text(L10n.t("ob.\(page + 1).body")).font(Typo.body).foregroundStyle(.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                    if page == 2 {
                        VStack(alignment: .leading, spacing: 6) {
                            Toggle(L10n.t("rem.water"), isOn: $s.waterOn)
                            Toggle(L10n.t("rem.stretch"), isOn: $s.stretchOn)
                            Toggle(L10n.t("rem.eyes"), isOn: $s.eyesOn)
                        }.toggleStyle(.switch).controlSize(.small).font(Typo.body).padding(.top, 4)
                    }
                    Spacer(minLength: 0)
                }
                .id(page).transition(.asymmetric(insertion: .offset(x: 24).combined(with: .opacity), removal: .opacity))
            }
            .padding(.horizontal, 32).padding(.top, 28).padding(.bottom, 64)
            VStack {
                Spacer()
                HStack {
                    if page > 0 { PillAction(title: L10n.t("ob.back"), tint: .white.opacity(0.12)) { go(page - 1) }.frame(width: 96) }
                    Spacer()
                    HStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { i in Capsule().fill(.white.opacity(i == page ? 0.9 : 0.25)).frame(width: i == page ? 18 : 6, height: 6) }
                    }.accessibilityElement().accessibilityLabel("Step \(page + 1) of 3")
                    Spacer()
                    PillAction(title: page == 2 ? L10n.t("ob.done") : L10n.t("ob.next"), tint: Light.water.mid) { page == 2 ? finish() : go(page + 1) }
                        .frame(width: 110).keyboardShortcut(.defaultAction)
                }
                .padding(.horizontal, 28).padding(.bottom, 22)
            }
        }
        .foregroundStyle(.white)
        .frame(width: 560, height: 340)
        .environment(\.colorScheme, .dark)
    }

    private func go(_ p: Int) { withAnimation(Motion.page) { page = p } }
}

@MainActor
enum Onboarding {
    private static var window: NSWindow?

    /// Shows once. No permission prompts here.
    static func showIfNeeded(settings: Settings) {
        guard !settings.onboarded, window == nil else { return }
        let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.titleVisibility = .hidden; w.isMovableByWindowBackground = true; w.backgroundColor = .black
        w.title = L10n.t("ob.window")
        w.titlebarAppearsTransparent = true
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: OnboardingView(s: settings) {
            settings.onboarded = true; window?.close(); window = nil
        })
        w.center()
        window = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }
}
