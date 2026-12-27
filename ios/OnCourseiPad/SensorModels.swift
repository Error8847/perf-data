import Foundation

struct Vector3: Equatable {
    let x: Double
    let y: Double
    let z: Double
}

enum PressureTrend: String {
    case unknown = "UNKNOWN"
    case rising = "RISING"
    case falling = "FALLING"
    case steady = "STEADY"
}

struct SensorSnapshot {
    var pressureHPA: Double?
    var relativeAltitudeMeters: Double?
    var absoluteAltitudeMeters: Double?
    var absoluteAltitudeAccuracyMeters: Double?
    var estimatedAltitudeMeters: Double?
    var estimatedAltitudeIsRelative = false
    var accelerationG: Vector3?
    var linearAccelerationG: Vector3?
    var rotationRateRadPerSecond: Vector3?
    var rollRadians: Double?
    var pitchRadians: Double?
    var yawRadians: Double?
    var magneticHeadingDegrees: Double?
    var magneticFieldMicroTesla: Vector3?
    var pressureTrend: PressureTrend = .unknown
    var timestamp: Date?
    var isLive = false

    /// Standard-atmosphere pressure altitude, using 1013.25 hPa as the
    /// sea-level reference. This is not the same as calibrated true altitude.
    var pressureAltitudeMeters: Double? {
        guard let pressureHPA = pressureHPA, pressureHPA > 0 else { return nil }
        return 44330.0 * (1.0 - pow(pressureHPA / 1013.25, 1.0 / 5.255))
    }

    var pressureAltitudeFeet: Double? {
        pressureAltitudeMeters.map { $0 * 3.280839895 }
    }

    var relativeAltitudeFeet: Double? {
        relativeAltitudeMeters.map { $0 * 3.280839895 }
    }

    var estimatedAltitudeFeet: Double? {
        estimatedAltitudeMeters.map { $0 * 3.280839895 }
    }
}

/// A deliberately explicit, advisory feed for an EFIS view or a WKWebView
/// bridge. It does not silently replace GPS or crew-entered flight data.
struct EFISSensorFeed {
    let pressureHPA: Double?
    let pressureInHg: Double?
    let pressureAltitudeFeet: Double?
    let estimatedAltitudeFeet: Double?
    let relativeAltitudeFeet: Double?
    let magneticHeadingDegrees: Double?
    let pitchDegrees: Double?
    let rollDegrees: Double?
    let linearAccelerationG: Vector3?
    let rotationRateDegreesPerSecond: Vector3?
    let pressureTrend: PressureTrend
    let timestamp: Date?
    let isEstimatedAltitude: Bool

    var json: String {
        func nullable(_ value: Double?) -> Any {
            if let value = value { return value }
            return NSNull()
        }
        func vector(_ value: Vector3?) -> Any {
            guard let value = value else { return NSNull() }
            return ["x": value.x, "y": value.y, "z": value.z]
        }
        let object: [String: Any] = [
            "pressureHPA": nullable(pressureHPA),
            "pressureInHg": nullable(pressureInHg),
            "pressureAltitudeFeet": nullable(pressureAltitudeFeet),
            "estimatedAltitudeFeet": nullable(estimatedAltitudeFeet),
            "relativeAltitudeFeet": nullable(relativeAltitudeFeet),
            "magneticHeadingDegrees": nullable(magneticHeadingDegrees),
            "pitchDegrees": nullable(pitchDegrees),
            "rollDegrees": nullable(rollDegrees),
            "linearAccelerationG": vector(linearAccelerationG),
            "rotationRateDegreesPerSecond": vector(rotationRateDegreesPerSecond),
            "pressureTrend": pressureTrend.rawValue,
            "timestampUnix": nullable(timestamp?.timeIntervalSince1970),
            "isEstimatedAltitude": isEstimatedAltitude,
            "advisory": true
        ]
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }
}

extension SensorSnapshot {
    var efisFeed: EFISSensorFeed {
        EFISSensorFeed(
            pressureHPA: pressureHPA,
            pressureInHg: pressureHPA.map { $0 * 0.0295299831 },
            pressureAltitudeFeet: pressureAltitudeFeet,
            estimatedAltitudeFeet: estimatedAltitudeFeet,
            relativeAltitudeFeet: relativeAltitudeFeet,
            magneticHeadingDegrees: magneticHeadingDegrees,
            pitchDegrees: pitchRadians.map { $0 * 180.0 / Double.pi },
            rollDegrees: rollRadians.map { $0 * 180.0 / Double.pi },
            linearAccelerationG: linearAccelerationG,
            rotationRateDegreesPerSecond: rotationRateRadPerSecond.map {
                Vector3(x: $0.x * 180.0 / Double.pi,
                        y: $0.y * 180.0 / Double.pi,
                        z: $0.z * 180.0 / Double.pi)
            },
            pressureTrend: pressureTrend,
            timestamp: timestamp,
            isEstimatedAltitude: estimatedAltitudeIsRelative
        )
    }
}
