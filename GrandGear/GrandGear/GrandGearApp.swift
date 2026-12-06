import GrandGearSim
import SwiftUI

final class Boot: ObservableObject {
    let data: GameData?
    let failure: String

    init() {
        do {
            data = try GameData.load()
            failure = ""
        } catch {
            data = nil
            failure = "\(error)"
        }
    }
}

struct FailureText: View {
    let text: String

    var body: some View {
        Text(text)
            .foregroundColor(Theme.text.color)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg.color.ignoresSafeArea())
            .accessibilityIdentifier("failure")
    }
}

struct RootView: View {
    let data: GameData
    @StateObject private var wallet: Wallet
    @State private var carIndex = 0
    @State private var mile = false
    @State private var place = Place.menu
    @Environment(\.scenePhase) private var phase
    @State private var race: RaceGame?
    @State private var dyno: DynoGame?
    @State private var failure: String?

    init(data: GameData) {
        self.data = data
        _wallet = StateObject(
            wrappedValue: Wallet(config: data.economy, time: .device(offsetMs: RootView.clockOffsetMs), store: .standard, seed: .random(in: .min ... .max))
        )
    }

    private enum Place {
        case menu
        case garage
        case stock
        case rewards
    }

    private static var clockOffsetMs: Int64 {
        #if DEBUG
        return Int64(UserDefaults.standard.double(forKey: "clockOffsetMs"))
        #else
        return 0
        #endif
    }

    private func start() {
        var chosen = data
        chosen.carIndex = carIndex
        do {
            race = try RaceGame(data: chosen, wallet: wallet, distanceM: mile ? Sim.mileM : Sim.halfMileM)
        } catch {
            failure = "\(error)"
        }
    }

    private func openDyno() {
        var chosen = data
        chosen.carIndex = carIndex
        dyno = DynoGame(data: chosen)
    }

    var body: some View {
        Group {
            if let failure {
                FailureText(text: failure)
            } else if let race {
                RaceView(game: race) {
                    race.close()
                    self.race = nil
                }
                .id(ObjectIdentifier(race))
            } else if let dyno {
                DynoView(game: dyno) {
                    dyno.close()
                    self.dyno = nil
                }
            } else {
                switch place {
                case .menu:
                    MenuView(data: data, wallet: wallet, carIndex: $carIndex, mile: $mile, garage: { place = .garage }, rewards: { place = .rewards }, start: start)
                case .garage:
                    GarageView(data: data, wallet: wallet, carIndex: $carIndex, stock: { place = .stock }, dyno: openDyno) { place = .menu }
                case .stock:
                    StockView(texts: data.texts, wallet: wallet) { place = .garage }
                case .rewards:
                    RewardsView(texts: data.texts, wallet: wallet) { place = .menu }
                }
            }
        }
        .onChange(of: phase) { now in
            if now == .active { wallet.tick() } else { wallet.save() }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}

@main
struct GrandGearApp: App {
    @StateObject private var boot = Boot()

    var body: some Scene {
        WindowGroup {
            if let data = boot.data {
                RootView(data: data)
            } else {
                FailureText(text: boot.failure)
            }
        }
    }
}
