# QA findings

## ENV-01 — Pixel 7 cannot start on the host

Severity: blocking for Android QA. Priority: P0 for this run. Reproduced twice.

1. Run flutter emulators --launch Pixel_7.
2. Retry directly with the SDK emulator executable, -avd Pixel_7 -no-snapshot-save -verbose.
3. Check adb devices -l.

Expected: device is online. Actual: both launch attempts exited 1 and ADB listed no devices. The diagnostic launch reported: Your device does not have enough disk space to run avd: Pixel_7. C: had 576618496 bytes available when checked. Free host disk space or provide an already-running authorized emulator with the app installed. No application defect was reproduced on device.


## ENV-02 — Maestro smoke runner loses its device server

Severity: blocking for Maestro flow execution. Priority: P0 for automated coverage. With emulator-5554 online and Ayubo installed, run the JUnit smoke, then retry with --no-reinstall-driver. Expected: launch and Home assertion execute. Actual: each runner aborted at deviceInfo with DeviceServerDiedException and gRPC UNAVAILABLE. Maestro hierarchy still worked. Evidence: smoke.xml and smoke-retry.xml. Investigate Android instrumentation and the Maestro transport before drawing conclusions from the JUnit errors.

## APP-01 — Android ANR observed during Cart navigation

Severity: major interruption of shopping navigation. Priority: P1. From Home in the running build, locate Cart in Maestro hierarchy and tap its accessibility bounds using ADB. Expected: the guest Cart appears and remains responsive. Actual: the guest prompt was missing and Android focused an Application Not Responding dialog. The app-filtered event recorded an input dispatch timeout. The same navigation passed after an app process restart. One observed occurrence, not reproduced on the subsequent attempt. The root cause and causal link to Cart are unverified. Collect a main-thread trace on recurrence and correlate timestamps with app startup and tap events.

