import Foundation

/// Reads an Int from a JSON value: a number, or a string such as "0x3434" or "12".
func jsonInt(_ value: Any?) -> Int? {
    if let number = value as? NSNumber { return number.intValue }
    if let string = value as? String {
        let trimmed = string.trimmingCharacters(in: .whitespaces)
        if trimmed.lowercased().hasPrefix("0x") { return Int(trimmed.dropFirst(2), radix: 16) }
        return Int(trimmed)
    }
    return nil
}

func jsonDouble(_ value: Any?) -> Double? {
    (value as? NSNumber)?.doubleValue
}

/// Rotates a point clockwise (screen coordinates, y down) around an origin.
func rotatePoint(_ x: Double, _ y: Double, originX: Double, originY: Double, degrees: Double) -> (Double, Double) {
    guard degrees != 0 else { return (x, y) }
    let angle = degrees * .pi / 180
    let dx = x - originX
    let dy = y - originY
    return (originX + dx * cos(angle) - dy * sin(angle), originY + dx * sin(angle) + dy * cos(angle))
}

