public final class SeedRandom {
    private var state: UInt64

    public init(seed: Int64) {
        state = UInt64(bitPattern: seed)
    }

    public func nextLong() -> Int64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Int64(bitPattern: z ^ (z >> 31))
    }

    public func nextInt(bound: Int) throws -> Int {
        try require(bound > 0, "bound must be positive")
        return below(bound)
    }

    func below(_ bound: Int) -> Int {
        Int((UInt64(bitPattern: nextLong()) >> 1) % UInt64(bound))
    }
}
