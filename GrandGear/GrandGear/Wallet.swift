import Foundation
import GrandGearSim

final class Wallet: ObservableObject {
    private static let dayS = 86_400.0

    let economy: Economy
    private var opSeq = 0

    init(config: EconomyConfig) {
        economy = Economy(config)
    }

    static func day(_ now: Date) -> Int64 {
        Int64((now.timeIntervalSince1970 / dayS).rounded(.down))
    }

    var today: Int64 { Wallet.day(Date()) }

    var balance: Int { economy.balance }

    var nextRaceReward: Int { economy.nextRaceReward(today, economy.config.freeRaceReward) }

    var raceRewardsLeft: Int { economy.raceRewardsLeft(today) }

    func nextOp(_ kind: String) -> String {
        defer { opSeq += 1 }
        return "\(kind)-\(opSeq)"
    }

    func buy(_ opId: String, carId: String, partId: String) -> BuyResult {
        objectWillChange.send()
        return economy.buy(opId, carId, partId)
    }

    func payRace() -> Int {
        objectWillChange.send()
        return economy.rewardRace(nextOp("race"), economy.config.freeRaceReward, today)
    }
}

struct RewardLine {
    let text: String
    let paid: Bool

    init(texts: Texts, amount: Int, limitKey: String) {
        paid = amount > 0
        text = paid ? texts.plural("grand_gear_common_reward_credits", amount) : texts.get(limitKey)
    }
}

struct BuyOffer {
    let part: PartDef
    let opId: String
    let name: String
    let desc: String
    let price: String
    let balance: String
    let after: String?
    let missing: String?
    let stock: String
    let hint: Bool

    var canBuy: Bool { missing == nil }

    init(texts: Texts, wallet: Wallet, carId: String, part: PartDef, hint: Bool) {
        self.part = part
        self.hint = hint
        opId = wallet.nextOp("buy")
        name = texts.get(part.nameKey)
        desc = texts.get(part.descKey)
        price = texts.integer(part.price)
        balance = texts.integer(wallet.balance)
        let short = part.price - wallet.balance
        let have = wallet.economy.count(carId, part.id)
        if short > 0 {
            after = nil
            missing = texts.plural("grand_gear_garage_buy_missing", short)
            stock = String(have)
        } else {
            after = texts.integer(wallet.balance - part.price)
            missing = nil
            stock = "\(have) > \(have + 1)"
        }
    }
}

enum Garage {
    static let tuningSlots: Set<String> = ["ecu", "gearbox", "suspension"]
    static let badgeLimit = 99

    static func parts(_ config: EconomyConfig) -> [PartDef] {
        config.parts.filter { tuningSlots.contains($0.slot) }
    }

    static func shown(_ have: Int) -> String {
        have > badgeLimit ? "\(badgeLimit)+" : String(have)
    }
}
