func javaMax(_ a: Double, _ b: Double) -> Double {
    if a.isNaN || b.isNaN { return .nan }
    if a == 0 && b == 0 { return a.sign == .minus ? b : a }
    return a > b ? a : b
}

func javaMin(_ a: Double, _ b: Double) -> Double {
    if a.isNaN || b.isNaN { return .nan }
    if a == 0 && b == 0 { return a.sign == .minus ? a : b }
    return a < b ? a : b
}

func coerce(_ value: Double, _ low: Double, _ high: Double) -> Double {
    if value < low { return low }
    if value > high { return high }
    return value
}

func coerceAtMost(_ value: Double, _ high: Double) -> Double {
    value > high ? high : value
}

func javaInt(_ value: Double) -> Int {
    if value.isNaN { return 0 }
    return Int(Swift.max(Swift.min(value, 2_147_483_647.0), -2_147_483_648.0))
}
