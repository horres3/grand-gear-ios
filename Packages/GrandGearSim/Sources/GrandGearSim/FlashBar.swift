public enum FlashZone: Int, CaseIterable, Hashable {
    case red
    case grey
    case blue
    case purple
}

public enum FlashOutcome: Int, Hashable {
    case running
    case burned
    case nothing
    case blue
    case purple
}

public struct FlashBarConfig: Equatable {
    public let layout: [FlashZone]
    public let rareLayout: [FlashZone]
    public let epicPurples: Int
    public let passS: Double
    public let passesPerMove: Int
    public let attempts: Int
    public let blueShare: Double
    public let purpleShare: Double

    public var sectors: Int { layout.count }

    public var passSteps: Int { Int((passS / Sim.dt + 0.5).rounded(.down)) }

    public func layoutFor(_ tier: PartTier) -> [FlashZone] { tier == .rare ? rareLayout : layout }

    public func purplesFor(_ tier: PartTier) -> Int { tier == .epic ? epicPurples : 1 }

    public init(
        layout: [FlashZone], rareLayout: [FlashZone], epicPurples: Int, passS: Double, passesPerMove: Int, attempts: Int, blueShare: Double,
        purpleShare: Double
    ) throws {
        self.layout = layout
        self.rareLayout = rareLayout
        self.epicPurples = epicPurples
        self.passS = passS
        self.passesPerMove = passesPerMove
        self.attempts = attempts
        self.blueShare = blueShare
        self.purpleShare = purpleShare
        try require(layout.count >= 8, "the bar needs at least 8 sectors")
        try require(!layout.contains(.purple) && !rareLayout.contains(.purple), "the purple sector is placed by the seed, not by the layout")
        try require(rareLayout.count == layout.count, "the rare layout must have as many sectors as the common one")
        try require(layout.indices.allSatisfy { layout[$0] != .blue || rareLayout[$0] == .blue }, "the rare layout must keep every blue sector")
        try require(
            rareLayout.filter { $0 == .blue }.count > layout.filter { $0 == .blue }.count, "the rare layout must hold more blue sectors"
        )
        try require(rareLayout.contains(.red), "the rare layout needs red sectors")
        try require(epicPurples >= 2 && epicPurples * 4 <= layout.count, "bad number of purple sectors for the epic part")
        try require(layout.contains(.blue) && layout.contains(.red) && layout.contains(.grey), "the bar needs red, grey and blue sectors")
        try require(passS > 0 && passSteps >= layout.count, "the cursor must spend at least one step in every sector")
        try require(passesPerMove >= 1 && attempts >= 1, "bad passes or attempts")
        try require(blueShare > 0 && blueShare < purpleShare && purpleShare <= 1.0, "shares must grow from blue to purple and stay within 1")
    }
}

public enum FlashBarLoader {
    public static func fromJson(_ text: String) throws -> FlashBarConfig {
        guard let root = try Json.parse(text).object else { throw SimError("flash bar: the root must be an object") }
        func num(_ key: String) throws -> Double {
            guard let value = root[key]?.number else { throw SimError("flash bar: \(key) is missing") }
            return value
        }
        func int(_ key: String) throws -> Int {
            guard let value = Int(exactly: try num(key)) else { throw SimError("flash bar: \(key) must be a whole number") }
            return value
        }
        func zones(_ key: String) throws -> [FlashZone] {
            guard let letters = root[key]?.string else { throw SimError("flash bar: \(key) is missing") }
            return try letters.map { letter in
                switch letter {
                case "R": return .red
                case "G": return .grey
                case "B": return .blue
                default: throw SimError("flash bar: \(key) has an unknown sector '\(letter)'")
                }
            }
        }
        return try FlashBarConfig(
            layout: zones("layout"),
            rareLayout: zones("layoutRare"),
            epicPurples: int("purpleSectorsEpic"),
            passS: num("passS"),
            passesPerMove: int("passesPerMove"),
            attempts: int("attempts"),
            blueShare: num("blueShare"),
            purpleShare: num("purpleShare")
        )
    }
}

public final class FlashBarRun {
    public let tier: PartTier
    private let cfg: FlashBarConfig
    private let random: SeedRandom
    private let layout: [FlashZone]
    private var purples: [Int]
    private var epoch = 0
    public private(set) var steps = 0
    public private(set) var attemptsLeft: Int
    public private(set) var outcome = FlashOutcome.running
    public private(set) var lastPress: FlashZone?

    public init(_ cfg: FlashBarConfig, seed: Int64, tier: PartTier = .common, extraAttempts: Int = 0) throws {
        try require(extraAttempts >= 0, "extra attempts must not be negative")
        self.cfg = cfg
        self.tier = tier
        random = SeedRandom(seed: seed)
        layout = cfg.layoutFor(tier)
        purples = Array(repeating: 0, count: cfg.purplesFor(tier))
        attemptsLeft = cfg.attempts + extraAttempts
        for i in purples.indices {
            var place = random.below(cfg.sectors)
            while taken(place, i) { place = random.below(cfg.sectors) }
            purples[i] = place
        }
    }

    private func taken(_ place: Int, _ upTo: Int) -> Bool {
        for k in 0..<upTo where purples[k] == place { return true }
        return false
    }

    public var purpleSector: Int { purples[0] }

    public var purpleSectors: [Int] { purples }

    public var finished: Bool { outcome != .running }

    public var pass: Int { steps / cfg.passSteps }

    public var position: Double {
        let f = (Double(steps % cfg.passSteps) + 0.5) / Double(cfg.passSteps)
        return pass % 2 == 0 ? f : 1.0 - f
    }

    public var sector: Int { Swift.min(Int(position * Double(cfg.sectors)), cfg.sectors - 1) }

    public var zone: FlashZone { zoneAt(sector) }

    public var share: Double {
        switch outcome {
        case .blue: return cfg.blueShare
        case .purple: return cfg.purpleShare
        default: return 0.0
        }
    }

    public func zoneAt(_ sector: Int) -> FlashZone { taken(sector, purples.count) ? .purple : layout[sector] }

    public func step(press: Bool) {
        if finished { return }
        if press {
            let hit = zone
            lastPress = hit
            switch hit {
            case .red: outcome = .burned
            case .blue: outcome = .blue
            case .purple: outcome = .purple
            case .grey:
                attemptsLeft -= 1
                if attemptsLeft == 0 { outcome = .nothing }
            }
            if finished { return }
        }
        steps += 1
        let now = pass / cfg.passesPerMove
        while epoch < now {
            epoch += 1
            for i in purples.indices { purples[i] = nextPlace(purples[i], i) }
        }
    }

    private func nextPlace(_ from: Int, _ index: Int) -> Int {
        while true {
            let to = random.below(cfg.sectors)
            if (to - from > 1 || from - to > 1) && !taken(to, index) { return to }
        }
    }

    public static func replay(
        _ cfg: FlashBarConfig, seed: Int64, presses: [Int], maxSteps: Int, tier: PartTier = .common, extraAttempts: Int = 0
    ) throws -> FlashBarRun {
        let run = try FlashBarRun(cfg, seed: seed, tier: tier, extraAttempts: extraAttempts)
        while !run.finished && run.steps < maxSteps { run.step(press: presses.contains(run.steps)) }
        return run
    }
}
