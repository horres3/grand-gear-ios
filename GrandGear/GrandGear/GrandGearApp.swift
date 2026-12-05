import SwiftUI

final class Boot: ObservableObject {
    let game: RaceGame?
    let failure: String

    init() {
        do {
            game = try RaceGame(data: try GameData.load())
            failure = ""
        } catch {
            game = nil
            failure = "\(error)"
        }
    }
}

@main
struct GrandGearApp: App {
    @StateObject private var boot = Boot()

    var body: some Scene {
        WindowGroup {
            if let game = boot.game {
                RaceView(game: game)
            } else {
                Text(boot.failure)
                    .foregroundColor(Theme.text.color)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.bg.color.ignoresSafeArea())
                    .accessibilityIdentifier("failure")
            }
        }
    }
}
