public struct StripStep: Equatable {
    static let maxTaps = 50

    public let id: String
    public let taps: Int
    public let perCylinder: Int
    public let after: [String]

    public init(id: String, taps: Int = 0, perCylinder: Int = 0, after: [String] = []) throws {
        try require(plainId(id), "strip: step id '\(id)' must not be empty or hold quotes, backslashes or control characters")
        try require(
            (0...StripStep.maxTaps).contains(taps) && (0...StripStep.maxTaps).contains(perCylinder) && taps + perCylinder > 0,
            "strip: step \(id) needs 1..\(StripStep.maxTaps) taps"
        )
        self.id = id
        self.taps = taps
        self.perCylinder = perCylinder
        self.after = after
    }

    public func count(cylinders: Int) -> Int { taps + perCylinder * cylinders }
}

public struct StripPlan: Equatable {
    public let steps: [StripStep]

    public init(steps: [StripStep]) throws {
        try require(!steps.isEmpty, "strip: a plan needs at least one step")
        var earlier = Set<String>()
        for step in steps {
            let missing = step.after.filter { !earlier.contains($0) }
            try require(missing.isEmpty, "strip: step \(step.id) is held by \(kotlinList(missing)), which are not earlier steps")
            try require(earlier.insert(step.id).inserted, "strip: step \(step.id) repeats")
        }
        self.steps = steps
    }

    public func total(cylinders: Int) -> Int { steps.reduce(0) { $0 + $1.count(cylinders: cylinders) } }
}

func plainId(_ text: String) -> Bool {
    !text.isEmpty && text.unicodeScalars.allSatisfy { $0 != "\"" && $0 != "\\" && $0.value >= 32 }
}

func kotlinList(_ items: [String]) -> String {
    "[" + items.joined(separator: ", ") + "]"
}
