import SwiftUI

struct EFISView: View {
    let feed: EFISSensorFeed

    var body: some View {
        SensorCard("EFIS SENSOR FEED") {
            Text("ADVISORY — VERIFY AGAINST APPROVED INSTRUMENTS")
                .font(.caption.bold())
                .foregroundColor(.orange)
            ReadoutRow(label: "Pressure", value: "\(UIFormat.number(feed.pressureHPA, digits: 1)) hPa / \(UIFormat.number(feed.pressureInHg, digits: 2)) inHg")
            ReadoutRow(label: "Pressure altitude", value: "\(UIFormat.number(feed.pressureAltitudeFeet, digits: 0)) ft · 1013.25 hPa ref")
            ReadoutRow(label: "Estimated altitude", value: "\(UIFormat.number(feed.estimatedAltitudeFeet, digits: 0)) ft")
            ReadoutRow(label: "Relative altitude", value: "\(UIFormat.number(feed.relativeAltitudeFeet, digits: 0)) ft from start")
            ReadoutRow(label: "Magnetic heading", value: feed.magneticHeadingDegrees.map { UIFormat.number($0, digits: 0) + "°" } ?? "Unavailable")
            ReadoutRow(label: "Pitch / Roll", value: "\(UIFormat.number(feed.pitchDegrees, digits: 1))° / \(UIFormat.number(feed.rollDegrees, digits: 1))°")
            ReadoutRow(label: "Linear acceleration", value: UIFormat.vector(feed.linearAccelerationG, digits: 2) + " g")
            ReadoutRow(label: "Rotation rate", value: UIFormat.vector(feed.rotationRateDegreesPerSecond, digits: 1) + " °/s")
            Text(feed.isEstimatedAltitude
                 ? "Altitude is estimated; calibrate or verify it before operational use."
                 : "Absolute altitude is supplied by Core Motion when available; verify its accuracy.")
                .font(.caption)
                .foregroundColor(.secondary)
            Text("Pressure trend: \(feed.pressureTrend.rawValue). This is not a weather forecast.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}
