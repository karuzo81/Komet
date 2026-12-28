import SwiftUI
import Combine
#if os(iOS)
import UIKit
#endif

@main
struct KometApp: App {
    var body: some Scene {
        #if os(macOS)
        Window("Komet", id: "game") {
            PlayView().frame(minWidth: 335, minHeight: 610)
        }
        .defaultSize(width: 420, height: 830)
        #else
        WindowGroup { PlayView() }
        #endif
    }
}

@MainActor
final class Session: ObservableObject {
    enum Menu {
        case pause, themes, restart, gameOver

        var labels: (icon: String, title: String, action: String) {
            switch self {
            case .pause: return ("pause.fill", "Pause", "Weiterspielen")
            case .themes: return ("paintpalette.fill", "Themes", "Weiterspielen")
            case .restart: return ("arrow.counterclockwise", "Neu starten?", "Neu starten")
            case .gameOver: return ("flag.checkered", "Spiel vorbei", "Nochmal spielen")
            }
        }

        var message: String? {
            switch self {
            case .pause:
                return "Zieh zum Zielen nach oben oder wie bei einer Schleuder nach unten. Lass oberhalb des Spielfelds los, um abzubrechen. Das grüne Plus gibt dir ab der nächsten Runde einen weiteren Ball."
            case .restart:
                return "Du beginnst wieder in Runde 1. Dein Rekord bleibt erhalten."
            case .themes, .gameOver: return nil
            }
        }
    }

    @Published var game: Game
    @Published private var pauseMenu: Menu?
    var menu: Menu? { game.phase == .over ? .gameOver : pauseMenu }
    @Published private(set) var tempo = 1
    @Published var best: Int
    @Published var blocks: BlockDesign {
        didSet { defaults.set(blocks.rawValue, forKey: "komet.blocks") }
    }
    @Published var backdrop: Backdrop {
        didSet { defaults.set(backdrop.rawValue, forKey: "komet.backdrop") }
    }
    private var ticker: AnyCancellable?
    private var lastTime = 0.0
    private var remainder = 0.0
    private let defaults: UserDefaults
    private let saveKey = "komet.round.v1"
    private let recordKey = "komet.best"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        blocks = BlockDesign(rawValue: defaults.string(forKey: "komet.blocks") ?? "") ?? .classic
        backdrop = Backdrop(rawValue: defaults.string(forKey: "komet.backdrop") ?? "") ?? .lake
        let saved = defaults.data(forKey: saveKey).flatMap { try? JSONDecoder().decode(Round.self, from: $0) }
        // Keep the randomized opening across launches, replacing old three-ball starts.
        var round = saved ?? Round()
        if round.level == 1 && round.count != 1 { round = Round() }
        round.freeTopLane()
        game = Game(round)
        best = max(defaults.integer(forKey: recordKey), saved?.level ?? 1)
        if round != saved { save() }
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(game.round), forKey: saveKey)
        best = max(best, game.round.level)
        defaults.set(best, forKey: recordKey)
    }

    func reset() {
        ticker = nil
        pauseMenu = nil
        tempo = 1
        game = Game()
        save()
    }

    func pause() {
        guard menu == nil else { return }
        ticker = nil
        pauseMenu = .pause
    }

    func toggleConfirmation() {
        guard let pauseMenu else { return }
        self.pauseMenu = pauseMenu == .pause ? .restart : .pause
    }

    func toggleThemes() {
        guard pauseMenu == .pause || pauseMenu == .themes else { return }
        pauseMenu = pauseMenu == .pause ? .themes : .pause
    }

    func resume() {
        pauseMenu = nil
        if game.phase == .firing || game.phase == .descending || game.round.tiles.contains(where: \.isFading) { run() }
    }

    func fire(_ v: Point) {
        guard menu == nil && game.phase == .ready else { return }
        game.shoot(v)
        run()
    }

    func cycleTempo() {
        switch tempo {
        case 1: tempo = 3
        case 3: tempo = 10
        default: tempo = 1
        }
    }

    private func run() {
        remainder = 0
        lastTime = ProcessInfo.processInfo.systemUptime
        ticker = Timer.publish(every: 1.0/60, on: .main, in: .common)
            .autoconnect().sink { [weak self] _ in self?.tick() }
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let multiplier = game.phase == .firing ? tempo : 1
        let frameTime = min(0.06, now-lastTime)
        let elapsed = frameTime * Double(multiplier) + remainder
        lastTime = now
        // Change the number of fixed steps, never the precision of a shot.
        let step = 1.0 / 180
        let steps = Int(elapsed / step)
        remainder = elapsed - Double(steps) * step
        var next = game
        var needsSave = false
        var collected = false
        for i in 0..<steps {
            next.update(step)
            needsSave = needsSave || next.events.contains(.save)
            collected = collected || next.events.contains(.bonus)
            // Leave time for drawing and input. Don't build up a backlog at high speed.
            if needsSave || next.phase == .ready || next.phase == .over { break }
            if multiplier > 3 && i % 3 == 2 && ProcessInfo.processInfo.systemUptime - now >= 0.007 {
                break
            }
        }
        next.updateColors(frameTime)
        game = next
        if needsSave { save() }
        #if os(iOS)
        if collected { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        #endif
        if game.phase == .ready || game.phase == .over {
            if tempo != 1 { tempo = 1 }
            if !game.round.tiles.contains(where: \.isFading) { ticker = nil }
        }
    }
}

struct PlayView: View {
    @StateObject private var session = Session()
    @Environment(\.scenePhase) private var scenePhase
    @GestureState private var aim: Aim?
    private let gold = Color(red: 1, green: 0.76, blue: 0.36)
    private let mint = Color(red: 0.37, green: 1, blue: 0.76)
    private let muted = Color(red: 0.66, green: 0.72, blue: 0.86)

    var body: some View {
        ZStack {
            Color(red: 0.036, green: 0.053, blue: 0.122).ignoresSafeArea()
            GeometryReader { geo in
                let h = geo.size.height
                let aspect = Game.width / Game.height
                let w = min(geo.size.width-24, (h-160)*aspect, 560)
                let extraSpace = max(0, h - 190 - w/aspect)
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    header.frame(height: 52)
                    stats.frame(height: 56)
                    Spacer(minLength: 0).frame(maxHeight: 18)
                    field.frame(width: w, height: w/aspect)
                    Spacer(minLength: 0).frame(maxHeight: 12)
                    controls.frame(height: 52)
                    Spacer(minLength: 0)
                }
                .padding(.top, min(48, extraSpace))
                .frame(width: w, height: h)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .disabled(session.menu != nil)
                .accessibilityHidden(session.menu != nil)
            }
            if let menu = session.menu {
                if menu == .themes { themePicker }
                else { menuCard(menu) }
            }
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active && session.game.phase == .firing { session.pause() }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Canvas { context, size in
                context.withCGContext { c in
                    c.scaleBy(x: size.width/21, y: size.height/21)
                    Art.comet(c)
                }
            }.frame(width: 32, height: 32)
            Text("KOMET").font(.system(size: 26, weight: .black, design: .rounded)).italic().tracking(1.3)
            Spacer()
            Button { session.pause() } label: {
                Image(systemName: "pause.fill").font(.system(size: 17, weight: .bold))
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.08), in: Circle().inset(by: 3))
            }.buttonStyle(.plain).accessibilityLabel("Pause")
        }
    }

    private func stat(_ label: String, _ symbol: String, _ value: Int, _ tint: Color) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).font(.system(size: 17, weight: .bold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 0) {
                Text(label).font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(muted)
                Text(Art.counter(value)).font(.system(size: 23, weight: .heavy, design: .rounded)).monospacedDigit()
                    .accessibilityLabel(String(value))
            }
        }.lineLimit(1).minimumScaleFactor(0.75)
    }

    private var stats: some View {
        HStack {
            stat("RUNDE", "square.stack.3d.up.fill", session.game.round.level, .cyan)
            Spacer()
            stat("BÄLLE", "circle.grid.2x2.fill", session.game.total, mint)
            Spacer()
            stat("REKORD", "trophy.fill", session.best, gold)
        }.padding(.horizontal, 6)
    }

    private func aimForDrag(_ drag: DragGesture.Value) -> Aim {
        Aim(translation: Point(drag.translation.width, drag.translation.height), localY: drag.location.y)
    }

    private var field: some View {
        let game = session.game
        let blocks = session.blocks, backdrop = session.backdrop
        let cancelling = aim?.aboveBoard == true
        let direction = game.phase == .ready && !cancelling ? (aim?.translation ?? game.openingHint) : nil
        return Canvas { context, size in
            context.withCGContext { c in
                c.scaleBy(x: size.width/Game.width, y: size.height/Game.height)
                Art.board(c, game: game, aim: direction, blocks: blocks, backdrop: backdrop)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12)
            .strokeBorder(cancelling ? gold : .white.opacity(0.12), lineWidth: cancelling ? 2 : 1))
        .overlay(alignment: .top) {
            if cancelling {
                Label("Zum Abbrechen loslassen", systemImage: "xmark.circle.fill")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(gold).padding(.top, 14)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .local)
            .updating($aim) { drag, value, _ in
                guard game.phase == .ready else { return }
                value = aimForDrag(drag)
            }.onEnded { drag in
                if let shot = aimForDrag(drag).shot { session.fire(shot) }
            })
    }

    private var volleyCounter: some View {
        let remaining = session.game.shotsLeft
        return Text(String(remaining))
            .font(.system(size: 19, weight: .heavy, design: .rounded)).monospacedDigit()
            .foregroundStyle(gold).lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityLabel("Noch \(remaining) Bälle abzuschießen")
    }

    @ViewBuilder private var controls: some View {
        if session.game.phase == .firing {
            ZStack(alignment: .trailing) {
                volleyCounter.frame(maxWidth: .infinity)
                Button { session.cycleTempo() } label: {
                    Label("\(session.tempo)×", systemImage: "forward.fill")
                        .foregroundStyle(session.tempo > 1 ? gold : .white)
                        .frame(width: 80, height: 44, alignment: .trailing).contentShape(Rectangle())
                }.accessibilityLabel("Tempo wechseln").accessibilityValue("\(session.tempo)-fach")
            }.font(.system(size: 15, weight: .bold, design: .rounded)).buttonStyle(.plain)
        } else {
            HStack(spacing: 7) {
                if aim?.aboveBoard == true {
                    Label("Zurück ins Feld zum Weiterzielen", systemImage: "arrow.down")
                } else if aim != nil {
                    Label("Über den oberen Rand zum Abbrechen", systemImage: "arrow.up")
                } else {
                    Text("● ×\(Art.counter(session.game.shotsLeft))").monospacedDigit().foregroundStyle(gold)
                    Text("Zum Zielen ziehen")
                }
            }.font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(muted)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func menuCard(_ menu: Session.Menu) -> some View {
        let (icon, title, action) = menu.labels
        return ZStack {
            Color.black.opacity(0.68).ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: icon).foregroundStyle(gold).font(.title)
                Text(title).font(.system(size: 32, weight: .black, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text("Runde \(session.game.round.level)   ·   Rekord \(session.best)").foregroundStyle(muted)
                if let message = menu.message {
                    Text(message)
                        .font(.subheadline).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                Button {
                    if menu == .pause { session.resume() } else { session.reset() }
                } label: {
                    Text(action).bold().frame(maxWidth: .infinity, minHeight: 48)
                        .background(gold, in: RoundedRectangle(cornerRadius: 13)).foregroundStyle(.black)
                }
                if menu == .pause {
                    Button { session.toggleThemes() } label: {
                        Label("Themes", systemImage: "paintpalette.fill").bold()
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 13))
                    }
                }
                if menu != .gameOver {
                    Button {
                        session.toggleConfirmation()
                    } label: {
                        Text(menu == .restart ? "Abbrechen" : "Neu starten")
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                }
            }.buttonStyle(.plain).padding(26).frame(maxWidth: 330)
                .background(Color(red: 0.085, green: 0.115, blue: 0.22), in: RoundedRectangle(cornerRadius: 26))
                .padding(16)
        }
    }
}

// MARK: - Theme selection

private extension PlayView {
    var themePicker: some View {
        let (icon, title, action) = Session.Menu.themes.labels
        let game = session.game, style = session.blocks, scene = session.backdrop
        return ZStack {
            Color(red: 0.036, green: 0.053, blue: 0.122).ignoresSafeArea()
            VStack(spacing: 14) {
                ZStack {
                    Label(title, systemImage: icon)
                        .font(.system(size: 23, weight: .heavy, design: .rounded))
                    HStack {
                        Button { session.toggleThemes() } label: {
                            Image(systemName: "chevron.left").font(.headline)
                                .frame(width: 44, height: 44).foregroundStyle(gold)
                        }.accessibilityLabel("Zurück zur Pause")
                        Spacer()
                    }
                }
                Canvas { context, size in
                    context.withCGContext { c in
                        c.scaleBy(x: size.width/Game.width, y: size.height/Game.height)
                        Art.board(c, game: game, aim: nil, blocks: style, backdrop: scene)
                    }
                }
                .aspectRatio(Game.width/Game.height, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.15)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel("Vorschau mit \(style.title) und \(scene.title)")

                VStack(alignment: .leading, spacing: 7) {
                    themeHeading("BLÖCKE")
                    HStack(spacing: 8) {
                        ForEach(BlockDesign.allCases, id: \.self) { design in
                            themeChoice(design.title, selected: design == style) {
                                session.blocks = design
                            } preview: { c, size in
                                let scale = min(size.width / 185, size.height / 115)
                                c.translateBy(x: size.width/2 - 100*scale, y: size.height/2 - 50*scale)
                                c.scaleBy(x: scale, y: scale)
                                Art.tile(c, Tile(0,0,1), design: design)
                                Art.tile(c, Tile(1,0,3), design: design)
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 7) {
                    themeHeading("HINTERGRUND")
                    HStack(spacing: 8) {
                        ForEach(Backdrop.allCases, id: \.self) { choice in
                            themeChoice(choice.title, selected: choice == scene) {
                                session.backdrop = choice
                            } preview: { c, size in
                                let scale = max(size.width / Game.width, size.height / Game.height)
                                c.translateBy(x: (size.width-Game.width*scale)/2,
                                              y: (size.height-Game.height*scale)*0.82)
                                c.scaleBy(x: scale, y: scale)
                                Art.background(c, choice)
                            }
                        }
                    }
                }
                Button { session.resume() } label: {
                    Text(action).bold().frame(maxWidth: .infinity, minHeight: 48)
                        .background(gold, in: RoundedRectangle(cornerRadius: 13)).foregroundStyle(.black)
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: 450)
        }
    }

    func themeHeading(_ text: String) -> some View {
        Text(text).font(.system(size: 11, weight: .bold)).tracking(1.3).foregroundStyle(muted)
    }

    func themeChoice(_ title: String, selected: Bool, action: @escaping () -> Void,
                     preview: @escaping (CGContext, CGSize) -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Canvas { context, size in
                    context.withCGContext { preview($0, size) }
                }
                .frame(height: 52)
                .background(.white.opacity(0.07))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(selected ? gold : .white.opacity(0.16), lineWidth: selected ? 2 : 1))
                Text(title).font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(selected ? gold : muted)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
