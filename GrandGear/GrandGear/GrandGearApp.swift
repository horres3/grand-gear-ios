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
    @State private var inGarage = false
    @State private var race: RaceGame?
    @State private var failure: String?

    init(data: GameData) {
        self.data = data
        _wallet = StateObject(wrappedValue: Wallet(config: data.economy))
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
            } else if inGarage {
                GarageView(data: data, wallet: wallet, carIndex: $carIndex) { inGarage = false }
            } else {
                MenuView(data: data, wallet: wallet, carIndex: $carIndex, mile: $mile, garage: { inGarage = true }, start: start)
            }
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
