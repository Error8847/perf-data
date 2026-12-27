# ON COURSE iPad — native Core Motion prototype

This is a new native iPadOS SwiftUI project. It does not modify the existing HTML deliverables or `keys.json`.

## Included

- `SensorManager.swift`: one `CMMotionManager` for accelerometer, gyroscope, magnetometer and fused device motion; `CMAltimeter` for relative and, when supported, absolute altitude.
- Barometric pressure conversion from Core Motion kPa to hPa, pressure trend, relative altitude, absolute altitude and calibrated estimated altitude.
- Three-axis acceleration, gravity-removed linear acceleration, rotation rate, roll/pitch/yaw and magnetic heading when a magnetic-north reference frame is available.
- `EFISView.swift` and `EFISSensorFeed`: an explicit advisory EFIS feed. `EFISSensorFeed.json` is available for a future WKWebView bridge.
- `Info.plist` includes `NSMotionUsageDescription` as required for barometer access on current iPadOS versions.

## Open and run

1. On a Mac with Xcode, open `OnCourseiPad.xcodeproj`.
2. Select a development team and an iPadOS deployment target of iOS/iPadOS 16 or later.
3. Run on a physical iPad. The simulator may not provide a barometer or magnetometer.
4. Allow **Motion & Fitness** when iPadOS asks. If access was denied, enable it in Settings for this app.
5. Tap **START SENSORS**. Use **CALIBRATE TO THIS ALTITUDE** with a known current altitude when absolute altitude is unavailable.

## Important limits

- `CMAltimeter.isRelativeAltitudeAvailable()` and `isAbsoluteAltitudeAvailable()` are checked at runtime. Hardware and OS support vary; an iPad may not provide every service.
- Relative altitude starts at zero. It is a change since the first reading, not automatically altitude above sea level.
- Core Motion pressure is kPa; the app multiplies by 10 for hPa.
- Pressure rising/falling/steady is a **pressure trend**, not a weather forecast. Actual weather condition requires a weather service such as WeatherKit and location permission; it is not inferred from pressure alone.
- Sensor/EFIS values are advisory and must be verified against approved instruments. They do not silently replace GPS or crew-entered data.
- This workspace is Linux and has no Swift compiler or Xcode. The source has been statically checked but has **not** been compiled or tested on a physical iPad here.

## Existing HTML integration

The native EFIS view is included. To embed the existing HTML application instead, add its standalone HTML as a bundle resource and use a WKWebView bridge that publishes `EFISSensorFeed.json` as an `oncourse:native-sensors` event. Do not enable that bridge for operational use until the JavaScript consumer and sensor source selection have been tested on the iPad.
