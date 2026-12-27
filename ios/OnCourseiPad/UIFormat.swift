import Foundation

enum UIFormat {
    static func number(_ value: Double?, digits: Int = 1) -> String {
        guard let value = value, value.isFinite else { return "—" }
        switch digits {
        case 0: return String(format: "%.0f", value)
        case 2: return String(format: "%.2f", value)
        default: return String(format: "%.1f", value)
        }
    }

    static func vector(_ value: Vector3?, scale: Double = 1, digits: Int = 1) -> String {
        guard let value = value else { return "—" }
        return "X \(number(value.x * scale, digits: digits))  Y \(number(value.y * scale, digits: digits))  Z \(number(value.z * scale, digits: digits))"
    }
}
