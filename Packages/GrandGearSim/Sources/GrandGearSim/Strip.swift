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

public enum StripTap: Equatable, CustomStringConvertible {
    case removed(stepId: String, finished: Bool)
    case more(stepId: String, left: Int)
    case held(stepId: String, by: String)
    case miss

    public var description: String {
        switch self {
        case let .removed(stepId, finished): return "Removed(stepId=\(stepId), finished=\(finished))"
        case let .more(stepId, left): return "More(stepId=\(stepId), left=\(left))"
        case let .held(stepId, by): return "Held(stepId=\(stepId), by=\(by))"
        case .miss: return "Miss"
        }
    }
}

public final class StripRun {
    static let maxCylinders = 16

    public let plan: StripPlan
    private var left: [Int]
    public private(set) var taps = 0

    public init(_ plan: StripPlan, cylinders: Int) throws {
        try require((1...StripRun.maxCylinders).contains(cylinders), "strip: \(cylinders) cylinders")
        self.plan = plan
        left = plan.steps.map { $0.count(cylinders: cylinders) }
    }

    public var finished: Bool { left.allSatisfy { $0 == 0 } }

    private func index(_ stepId: String) -> Int? { plan.steps.firstIndex { $0.id == stepId } }

    public func left(_ stepId: String) -> Int { index(stepId).map { left[$0] } ?? 0 }

    public func next() -> String? { left.firstIndex { $0 > 0 }.map { plan.steps[$0].id } }

    public func tap(_ stepId: String) -> StripTap {
        guard let i = index(stepId), left[i] > 0 else { return .miss }
        if let holder = plan.steps[i].after.first(where: { left[index($0)!] > 0 }) { return .held(stepId: stepId, by: holder) }
        left[i] -= 1
        taps += 1
        return left[i] > 0 ? .more(stepId: stepId, left: left[i]) : .removed(stepId: stepId, finished: finished)
    }
}
