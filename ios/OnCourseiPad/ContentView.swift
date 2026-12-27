import SwiftUI

struct ContentView: View {
    @StateObject private var model = SensorManager()
    @State private var referenceText = ""

    var body: some View {
        NavigationView {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    Text("ON COURSE · IPAD SENSORS")
                        .font(.title2.bold())
                    Text("Core Motion · advisory readings, not certified flight data")
                        .font(.subheadline)
                        .foregroundColor(.secondary)

                    HStack {
                        Button(model.isRunning ? "STOP SENSORS" : "START SENSORS") {
                            if model.isRunning { model.stop() } else { model.start() }
                        }
                        .buttonStyle(.borderedProminent)
                        Text(model.status)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    if let error = model.errorMessage {
                        Text(error)
                            .foregroundColor(.red)
                            .font(.caption)
                    }

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: 10) {
                        AvailabilityBadge(title: "BAROMETER", available: model.barometerAvailable)
                        AvailabilityBadge(title: "ABSOLUTE ALT", available: model.absoluteAltitudeAvailable)
                        AvailabilityBadge(title: "ACCELEROMETER", available: model.accelerometerAvailable)
                        AvailabilityBadge(title: "GYROSCOPE", available: model.gyroAvailable)
                        AvailabilityBadge(title: "MAGNETOMETER", available: model.magnetometerAvailable)
                        AvailabilityBadge(title: "DEVICE MOTION", available: model.deviceMotionAvailable)
                    }

                    SensorCard("BAROMETER / ALTITUDE") {
                        ReadoutRow(label: "Pressure", value: "\(UIFormat.number(model.snapshot.pressureHPA, digits: 1)) hPa")
                        ReadoutRow(label: "Pressure trend", value: model.snapshot.pressureTrend.rawValue)
                        ReadoutRow(label: "Relative altitude", value: "\(UIFormat.number(model.snapshot.relativeAltitudeFeet, digits: 0)) ft from start")
                        ReadoutRow(label: "Estimated altitude", value: "\(UIFormat.number(model.snapshot.estimatedAltitudeFeet, digits: 0)) ft")
                        if let accuracy = model.snapshot.absoluteAltitudeAccuracyMeters {
                            ReadoutRow(label: "Absolute accuracy", value: "\(UIFormat.number(accuracy, digits: 1)) m (1σ)")
                        }
                        Text("Pressure trend is rising/falling/steady only. It does not determine weather condition; a forecast needs a weather service and location.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    SensorCard("THREE-AXIS MOTION") {
                        ReadoutRow(label: "Accelerometer", value: UIFormat.vector(model.snapshot.accelerationG, digits: 2) + " g")
                        ReadoutRow(label: "Linear acceleration", value: UIFormat.vector(model.snapshot.linearAccelerationG, digits: 2) + " g")
                        ReadoutRow(label: "Gyroscope", value: UIFormat.vector(model.snapshot.rotationRateRadPerSecond, scale: 180.0 / Double.pi, digits: 1) + " °/s")
                        ReadoutRow(label: "Roll / Pitch / Yaw", value: "\(UIFormat.number(model.snapshot.rollRadians.map { $0 * 180.0 / Double.pi }, digits: 1))° / \(UIFormat.number(model.snapshot.pitchRadians.map { $0 * 180.0 / Double.pi }, digits: 1))° / \(UIFormat.number(model.snapshot.yawRadians.map { $0 * 180.0 / Double.pi }, digits: 1))°")
                        ReadoutRow(label: "Digital compass", value: model.snapshot.magneticHeadingDegrees.map { UIFormat.number($0, digits: 0) + "° magnetic" } ?? "Unavailable — magnetic-north frame required")
                        ReadoutRow(label: "Magnetic field", value: UIFormat.vector(model.snapshot.magneticFieldMicroTesla, digits: 1) + " µT")
                    }

                    SensorCard("ALTITUDE CALIBRATION") {
                        Text("Enter the known current altitude in meters. Calibration uses the relative barometer and is advisory.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("Reference altitude (m)", text: $referenceText)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .keyboardType(.numbersAndPunctuation)
                        Button("CALIBRATE TO THIS ALTITUDE") {
                            if let value = Double(referenceText) {
                                model.calibrate(to: value)
                            } else {
                                model.reportError("Enter a valid reference altitude in meters.")
                            }
                        }
                        .buttonStyle(.bordered)
                        if let reference = model.referenceAltitudeMeters {
                            Text("Reference offset: \(UIFormat.number(reference, digits: 1)) m")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    EFISView(feed: model.efisFeed)
                }
                .padding()
            }
            .navigationTitle("ON COURSE")
        }
    }
}

struct SensorCard<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            content
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.10))
        .cornerRadius(12)
    }
}

struct ReadoutRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(width: 125, alignment: .leading)
            Text(value)
                .font(.system(.body, design: .monospace))
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

struct AvailabilityBadge: View {
    let title: String
    let available: Bool

    var body: some View {
        HStack {
            Circle()
                .fill(available ? Color.green : Color.gray)
                .frame(width: 9, height: 9)
            Text(title)
                .font(.caption.bold())
            Spacer()
            Text(available ? "YES" : "NO")
                .font(.caption2)
                .foregroundColor(available ? .green : .secondary)
        }
        .padding(8)
        .background(Color.secondary.opacity(0.10))
        .cornerRadius(8)
    }
}
