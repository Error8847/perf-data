import Foundation
import CoreMotion
import Combine

final class SensorManager: ObservableObject {
    @Published private(set) var snapshot = SensorSnapshot()
    @Published private(set) var status = "Tap START SENSORS"
    @Published private(set) var errorMessage: String?
    @Published private(set) var isRunning = false
    @Published private(set) var referenceAltitudeMeters: Double?

    private let motionManager = CMMotionManager()
    private let relativeAltimeter = CMAltimeter()
    private let absoluteAltimeter = CMAltimeter()
    private var pressureSamples: [(date: Date, pressure: Double)] = []
    private var useCalibratedRelativeAltitude = false
    private var usesMagneticNorthFrame = false

    var barometerAvailable: Bool {
        CMAltimeter.isRelativeAltitudeAvailable()
    }
    var absoluteAltitudeAvailable: Bool {
        if #available(iOS 15.0, *) {
            return CMAltimeter.isAbsoluteAltitudeAvailable()
        }
        return false
    }
    var accelerometerAvailable: Bool { motionManager.isAccelerometerAvailable }
    var gyroAvailable: Bool { motionManager.isGyroAvailable }
    var magnetometerAvailable: Bool { motionManager.isMagnetometerAvailable }
    var deviceMotionAvailable: Bool { motionManager.isDeviceMotionAvailable }
    var efisFeed: EFISSensorFeed { snapshot.efisFeed }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        errorMessage = nil
        if #available(iOS 17.0, *) {
            switch CMAltimeter.authorizationStatus() {
            case .denied, .restricted:
                errorMessage = "Allow Motion & Fitness for this app in Settings to use the barometer."
            default:
                break
            }
        }
        status = "Starting sensors…"
        snapshot.isLive = true
        snapshot.timestamp = Date()
        snapshot.pressureTrend = .unknown
        snapshot.magneticHeadingDegrees = nil
        usesMagneticNorthFrame = false

        // Ten hertz is sufficient for this advisory EFIS display and reduces
        // battery use compared with leaving raw sensors at maximum rate.
        motionManager.accelerometerUpdateInterval = 0.1
        motionManager.gyroUpdateInterval = 0.1
        motionManager.deviceMotionUpdateInterval = 0.1
        motionManager.magnetometerUpdateInterval = 0.1

        var startedAny = false
        if motionManager.isAccelerometerAvailable {
            startedAny = true
            motionManager.startAccelerometerUpdates(to: .main) { [weak self] data, error in
                guard let self = self, let data = data, error == nil else {
                    self?.handle(error)
                    return
                }
                self.snapshot.accelerationG = Vector3(
                    x: data.acceleration.x,
                    y: data.acceleration.y,
                    z: data.acceleration.z)
                self.touch()
            }
        }

        if motionManager.isGyroAvailable {
            startedAny = true
            motionManager.startGyroUpdates(to: .main) { [weak self] data, error in
                guard let self = self, let data = data, error == nil else {
                    self?.handle(error)
                    return
                }
                self.snapshot.rotationRateRadPerSecond = Vector3(
                    x: data.rotationRate.x,
                    y: data.rotationRate.y,
                    z: data.rotationRate.z)
                self.touch()
            }
        }

        if motionManager.isMagnetometerAvailable {
            startedAny = true
            motionManager.startMagnetometerUpdates(to: .main) { [weak self] data, error in
                guard let self = self, let data = data, error == nil else {
                    self?.handle(error)
                    return
                }
                self.snapshot.magneticFieldMicroTesla = Vector3(
                    x: data.magneticField.x,
                    y: data.magneticField.y,
                    z: data.magneticField.z)
                self.touch()
            }
        }

        if motionManager.isDeviceMotionAvailable {
            startedAny = true
            let frames = CMMotionManager.availableAttitudeReferenceFrames()
            usesMagneticNorthFrame = frames.contains(.xMagneticNorthZVertical)
            let frame: CMAttitudeReferenceFrame = usesMagneticNorthFrame
                ? .xMagneticNorthZVertical
                : .xArbitraryZVertical
            motionManager.startDeviceMotionUpdates(using: frame, to: .main) { [weak self] data, error in
                guard let self = self, let data = data, error == nil else {
                    self?.handle(error)
                    return
                }
                let attitude = data.attitude
                self.snapshot.rollRadians = attitude.roll
                self.snapshot.pitchRadians = attitude.pitch
                self.snapshot.yawRadians = attitude.yaw
                self.snapshot.linearAccelerationG = Vector3(
                    x: data.userAcceleration.x,
                    y: data.userAcceleration.y,
                    z: data.userAcceleration.z)
                // A heading is meaningful only when Core Motion supplied a
                // magnetic/true-north reference frame. Never relabel an
                // arbitrary-frame yaw as a digital compass heading.
                self.snapshot.magneticHeadingDegrees = usesMagneticNorthFrame
                    ? Self.normalizedHeading(data.heading)
                    : nil
                self.touch()
            }
        }

        if CMAltimeter.isRelativeAltitudeAvailable() {
            startedAny = true
            relativeAltimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, error in
                guard let self = self, let data = data, error == nil else {
                    self?.handle(error)
                    return
                }
                // Core Motion reports pressure in kPa; the app displays hPa.
                let pressureHPA = data.pressure.doubleValue * 10.0
                self.updatePressure(
                    pressureHPA,
                    relativeAltitudeMeters: data.relativeAltitude.doubleValue)
            }
        }

        if #available(iOS 15.0, *), CMAltimeter.isAbsoluteAltitudeAvailable() {
            startedAny = true
            absoluteAltimeter.startAbsoluteAltitudeUpdates(to: .main) { [weak self] data, error in
                guard let self = self, let data = data, error == nil else {
                    self?.handle(error)
                    return
                }
                self.snapshot.absoluteAltitudeMeters = data.altitude.doubleValue
                self.snapshot.absoluteAltitudeAccuracyMeters = data.accuracy.doubleValue
                self.refreshEstimatedAltitude()
                self.touch()
            }
        }

        guard startedAny else {
            isRunning = false
            snapshot.isLive = false
            status = "No supported sensors on this device"
            return
        }
        status = usesMagneticNorthFrame
            ? "Sensors running · magnetic compass available"
            : "Sensors running · compass reference unavailable"
    }

    func stop() {
        motionManager.stopAccelerometerUpdates()
        motionManager.stopGyroUpdates()
        motionManager.stopMagnetometerUpdates()
        motionManager.stopDeviceMotionUpdates()
        relativeAltimeter.stopRelativeAltitudeUpdates()
        if #available(iOS 15.0, *) {
            absoluteAltimeter.stopAbsoluteAltitudeUpdates()
        }
        pressureSamples.removeAll()
        isRunning = false
        snapshot.isLive = false
        status = "Sensors stopped"
    }

    func reportError(_ message: String) {
        errorMessage = message
    }

    /// Calibrate the relative barometer to a known current altitude. The
    /// relative service starts at zero, so subtract its current reading first.
    func calibrate(to altitudeMeters: Double) {
        guard altitudeMeters.isFinite else {
            errorMessage = "Enter a valid reference altitude in meters."
            return
        }
        let currentRelative = snapshot.relativeAltitudeMeters ?? 0
        referenceAltitudeMeters = altitudeMeters - currentRelative
        useCalibratedRelativeAltitude = true
        errorMessage = nil
        refreshEstimatedAltitude()
        status = "Reference calibrated · estimated altitude is advisory"
    }

    deinit {
        motionManager.stopAccelerometerUpdates()
        motionManager.stopGyroUpdates()
        motionManager.stopMagnetometerUpdates()
        motionManager.stopDeviceMotionUpdates()
        relativeAltimeter.stopRelativeAltitudeUpdates()
        if #available(iOS 15.0, *) {
            absoluteAltimeter.stopAbsoluteAltitudeUpdates()
        }
    }

    private func updatePressure(_ pressureHPA: Double, relativeAltitudeMeters: Double) {
        let now = Date()
        pressureSamples.append((now, pressureHPA))
        pressureSamples.removeAll { now.timeIntervalSince($0.date) > 60 }
        if pressureSamples.count > 1,
           let first = pressureSamples.first,
           now.timeIntervalSince(first.date) >= 5 {
            let change = pressureHPA - first.pressure
            snapshot.pressureTrend = change >= 0.5 ? .rising
                : change <= -0.5 ? .falling
                : .steady
        }
        snapshot.pressureHPA = pressureHPA
        snapshot.relativeAltitudeMeters = relativeAltitudeMeters
        snapshot.timestamp = now
        refreshEstimatedAltitude()
        touch()
    }

    private func refreshEstimatedAltitude() {
        snapshot.estimatedAltitudeIsRelative = false
        if useCalibratedRelativeAltitude,
           let reference = referenceAltitudeMeters,
           let relative = snapshot.relativeAltitudeMeters {
            snapshot.estimatedAltitudeMeters = reference + relative
            snapshot.estimatedAltitudeIsRelative = true
        } else if let absolute = snapshot.absoluteAltitudeMeters {
            snapshot.estimatedAltitudeMeters = absolute
        } else if let reference = referenceAltitudeMeters,
                  let relative = snapshot.relativeAltitudeMeters {
            snapshot.estimatedAltitudeMeters = reference + relative
            snapshot.estimatedAltitudeIsRelative = true
        } else {
            snapshot.estimatedAltitudeMeters = nil
        }
    }

    private func touch() {
        snapshot.timestamp = Date()
        snapshot.isLive = true
    }

    private func handle(_ error: Error?) {
        guard let error = error else { return }
        DispatchQueue.main.async {
            self.errorMessage = error.localizedDescription
            self.status = "Sensor error"
        }
    }

    private static func normalizedHeading(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        var heading = value.truncatingRemainder(dividingBy: 360)
        if heading < 0 { heading += 360 }
        return heading
    }
}
