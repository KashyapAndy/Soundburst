//
//  AudioLevelMonitor.swift
//  Soundburst
//
//  Measures raw microphone input level (RMS) for in-room volume feedback.
//  Does not process or send audio anywhere — local monitoring only.
//

import AppKit
import AVFoundation
import Foundation

/// Why the monitor isn't measuring right now.
enum MonitorIssue: Equatable {
    case awaitingPermission
    case permissionDenied
    case noInputDevice
    case engineFailed

    var message: String {
        switch self {
        case .awaitingPermission: return "Waiting for microphone access"
        case .permissionDenied:   return "Microphone access needed — open Settings"
        case .noInputDevice:      return "No microphone found"
        case .engineFailed:       return "Microphone unavailable — retrying"
        }
    }
}

final class AudioLevelMonitor: ObservableObject {
    /// Current level 0...1 — the same value the menu bar color is decided from.
    @Published private(set) var level: Float = 0

    /// Green / Orange / Red for the menu bar icon, or `.unavailable` when not measuring.
    @Published private(set) var volumeLevel: VolumeLevel = .unavailable

    /// Set whenever `volumeLevel == .unavailable`.
    @Published private(set) var issue: MonitorIssue? = .awaitingPermission

    enum CalibrationState: Equatable {
        case idle
        case running(progress: Double)
        case succeeded
        case failed(String)
    }

    @Published private(set) var calibration: CalibrationState = .idle
    @Published private(set) var isCalibratedForCurrentDevice = false
    @Published private(set) var inputDeviceName = "Microphone"
    var hasEverCalibrated: Bool { CalibrationStore.hasAnyCalibration }

    private let engine = AVAudioEngine()
    private var classifier = LevelClassifier()
    /// Multiplies the noise-cleaned RMS into the 0...1 scale; set by calibration, per input device.
    private var gain: Float = CalibrationStore.defaultGain
    /// UID of the device actually being measured.
    private(set) var currentDeviceID: String?

    private static let preferredInputKey = "preferredInputDeviceUID"
    /// The user's chosen input, or nil to follow the system default. Falls back to the default while unplugged.
    @Published private(set) var preferredInputUID: String? = UserDefaults.standard.string(forKey: preferredInputKey)
    private var deviceObserver: AudioDevices.Observer?

    /// Today's totals, published about once a second.
    @Published private(set) var today = DailyStats()
    /// Each period's days before today; refreshed at launch and at midnight.
    @Published private(set) var earlier: [ReportPeriod: EarlierTotals] = [:]
    /// Audio is playing through speakers the mic can hear; readings may include it.
    @Published private(set) var speakerAudioActive = false
    /// Hourly history, recorded every audio block and saved to usage.json.
    private var history = UsageHistory()
    /// Local day / hour the current audio is filed under; refreshed by the 1 Hz tick.
    private var dayKey = UsageHistory.dayKey(for: Date())
    private var hourKey = UsageHistory.hourKey(for: Date())
    private var lastStatsTime: TimeInterval?
    private var activityTimer: Timer?
    private var ticksSinceSave = 0
    private static let saveIntervalTicks = 60
    /// Off when the file on disk must be left alone (see `UsageStore.load`).
    private var canSaveHistory = false
    private var hasUnsavedHistory = false
    /// Encoding and writing happen here, off the main thread, one save at a time.
    private let saveQueue = DispatchQueue(label: "io.anirudhkashyap.soundburst.usage-save", qos: .utility)

    private static let levelPublishInterval: TimeInterval = 1.0 / 20.0
    private static let levelPublishMinChange: Float = 0.005
    private var lastLevelPublishTime: TimeInterval?

    private struct CalibrationRun {
        var classifier = LevelClassifier()
        var startTime: TimeInterval?
        var samples: [Float] = []
        var lastPublishedProgress: Double = 0
    }
    private var calibrationRun: CalibrationRun?

    private var wantsRunning = false
    private var isRunning = false
    private var tapInstalled = false
    private var isRequestingAccess = false
    /// Bumped on every engine stop/start so late main-queue updates from an old tap are dropped.
    private var generation = 0
    private var retryTimer: Timer?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    func start() {
        guard !wantsRunning else { return }
        wantsRunning = true

        let center = NotificationCenter.default
        observers.append((center, center.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            // The engine stops itself on a real configuration change; ignore notifications while it still runs.
            guard let self, !self.engine.isRunning else { return }
            self.restart()
        }))
        deviceObserver = AudioDevices.Observer { [weak self] in
            self?.handleDeviceListChange()
        }
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        observers.append((workspaceCenter, workspaceCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.restart()
        }))

        loadHistory()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.activityTick()
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        activityTimer = timer

        attemptStart()
    }

    func stop() {
        guard wantsRunning else { return }
        wantsRunning = false
        for (center, token) in observers {
            center.removeObserver(token)
        }
        observers.removeAll()
        deviceObserver?.invalidate()
        deviceObserver = nil
        activityTimer?.invalidate()
        activityTimer = nil
        cancelRetry()
        stopEngine()
        saveHistoryBeforeQuitting()
    }

    // MARK: - Usage history and speaker activity (1 Hz)

    private func loadHistory() {
        let loaded = UsageStore.load()
        history = loaded.history
        canSaveHistory = loaded.canSave
        // Earlier 1.0 builds kept daily totals in UserDefaults: carry them over once.
        if canSaveHistory, UsageStore.importLegacyDailyTotals(into: &history) {
            if (try? UsageStore.save(history)) != nil {
                UsageStore.removeLegacyDailyTotals()
            } else {
                hasUnsavedHistory = true
            }
        }
        if history.prune() { hasUnsavedHistory = true }
        refreshClock()
        refreshEarlierTotals()
        today = history.total(for: dayKey)
    }

    private func refreshEarlierTotals() {
        let now = Date()
        earlier = Dictionary(uniqueKeysWithValues: ReportPeriod.allCases.map {
            ($0, EarlierTotals(period: $0, history: history, now: now))
        })
    }

    /// Totals for the period so far, including today.
    func total(for period: ReportPeriod) -> DailyStats {
        var sum = today
        if let past = earlier[period] { sum.add(past.stats) }
        return sum
    }

    /// Writes in the background, and only if something changed since the last save.
    private func saveHistory() {
        guard canSaveHistory, hasUnsavedHistory else { return }
        hasUnsavedHistory = false
        let snapshot = history
        saveQueue.async { [weak self] in
            do {
                try UsageStore.save(snapshot)
            } catch {
                // Disk full or similar: keep the totals marked as unsaved so the next save retries.
                DispatchQueue.main.async { self?.hasUnsavedHistory = true }
            }
        }
    }

    /// Waits for any save in progress, then writes the final totals before the app exits.
    private func saveHistoryBeforeQuitting() {
        guard canSaveHistory else { return }
        let snapshot = history
        saveQueue.sync { try? UsageStore.save(snapshot) }
        hasUnsavedHistory = false
    }

    private func refreshClock() {
        let now = Date()
        dayKey = UsageHistory.dayKey(for: now)
        hourKey = UsageHistory.hourKey(for: now)
    }

    private func activityTick() {
        let speakers = OutputActivity.speakerAudioActive()
        if speakers != speakerAudioActive { speakerAudioActive = speakers }

        let previousDay = dayKey
        refreshClock()
        if dayKey != previousDay {
            // Midnight: close out yesterday on disk; today starts from zero.
            if history.prune() { hasUnsavedHistory = true }
            refreshEarlierTotals()
            saveHistory()
        }
        let total = history.total(for: dayKey)
        if total != today { today = total }

        ticksSinceSave += 1
        if ticksSinceSave >= Self.saveIntervalTicks {
            ticksSinceSave = 0
            saveHistory()
        }
    }

    // MARK: - Input device selection

    /// Choose an input device by UID, or nil to follow the system default.
    func selectInput(uid: String?) {
        guard uid != preferredInputUID else { return }
        preferredInputUID = uid
        UserDefaults.standard.set(uid, forKey: Self.preferredInputKey)
        restart()
    }

    /// The preferred device if it's connected, otherwise the system default.
    private func resolveInputDevice() -> AudioInputDevice? {
        if let uid = preferredInputUID, let device = AudioDevices.inputDevice(withUID: uid) {
            return device
        }
        return AudioDevices.defaultInputDevice()
    }

    /// Devices plugged / unplugged or the default input changed: switch if we're not on the right device.
    private func handleDeviceListChange() {
        guard wantsRunning else { return }
        if isRunning {
            if resolveInputDevice()?.uid != currentDeviceID { restart() }
        } else {
            attemptStart()
        }
    }

    // MARK: - Engine lifecycle

    private func restart() {
        guard wantsRunning else { return }
        stopEngine()
        attemptStart()
    }

    private func attemptStart() {
        guard wantsRunning, !isRunning else { return }

        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            startEngine()
        case .notDetermined:
            setIssue(.awaitingPermission)
            guard !isRequestingAccess else { return }
            isRequestingAccess = true
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isRequestingAccess = false
                    self.attemptStart()
                }
            }
        case .denied, .restricted:
            // The user may grant access in System Settings; keep checking.
            setIssue(.permissionDenied)
            scheduleRetry()
        @unknown default:
            setIssue(.permissionDenied)
            scheduleRetry()
        }
    }

    private func startEngine() {
        guard let device = resolveInputDevice() else {
            setIssue(.noInputDevice)
            scheduleRetry()
            return
        }
        let input = engine.inputNode
        // Always point the input unit at the resolved device explicitly; once set it no longer follows the default.
        if let unit = input.audioUnit {
            var deviceID = device.id
            AudioUnitSetProperty(
                unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                &deviceID, UInt32(MemoryLayout<AudioDeviceID>.size)
            )
        }
        let format = input.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            setIssue(.noInputDevice)
            scheduleRetry()
            return
        }

        generation += 1
        let currentGeneration = generation
        let processor = TapProcessor()  // owned by the tap; only touched on the audio thread
        input.installTap(onBus: 0, bufferSize: 512, format: format) { [weak self] buffer, _ in
            guard let (sample, time) = processor.process(buffer) else { return }
            DispatchQueue.main.async {
                guard let self, self.generation == currentGeneration else { return }
                self.handle(raw: sample, at: time)
            }
        }
        tapInstalled = true

        do {
            try engine.start()
            isRunning = true
            cancelRetry()
            loadCalibration(for: device)
            classifier.reset()
            issue = nil
            volumeLevel = .green
            level = 0
        } catch {
            input.removeTap(onBus: 0)
            tapInstalled = false
            setIssue(.engineFailed)
            scheduleRetry()
        }
    }

    private func stopEngine() {
        generation += 1
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        engine.stop()
        isRunning = false
        classifier.reset()
        level = 0
        lastStatsTime = nil
        lastLevelPublishTime = nil
        if calibrationRun != nil {
            calibrationRun = nil
            calibration = .failed("The microphone changed — please try again.")
        }
    }

    private func setIssue(_ newIssue: MonitorIssue) {
        // Set `issue` before `volumeLevel` so observers of either see a consistent state.
        issue = newIssue
        volumeLevel = .unavailable
        level = 0
    }

    private func scheduleRetry() {
        guard retryTimer == nil else { return }
        retryTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.attemptStart()
        }
    }

    private func cancelRetry() {
        retryTimer?.invalidate()
        retryTimer = nil
    }

    // MARK: - Calibration

    /// Records ~8 s of normal speech and sets the gain so it lands in the green zone.
    func startCalibration() {
        guard isRunning else {
            calibration = .failed(issue?.message ?? "Microphone unavailable")
            return
        }
        calibrationRun = CalibrationRun()
        calibration = .running(progress: 0)
    }

    /// Clears a finished result (e.g. when the calibration window reopens).
    func resetCalibrationState() {
        if calibrationRun == nil { calibration = .idle }
    }

    private func loadCalibration(for device: AudioInputDevice) {
        // Core Audio UIDs match the AVCaptureDevice uniqueIDs used by earlier builds, so saved calibrations carry over.
        currentDeviceID = device.uid
        inputDeviceName = device.name
        if let normal = CalibrationStore.normalLevel(forDevice: currentDeviceID) {
            gain = Calibration.gain(forNormalLevel: normal)
            isCalibratedForCurrentDevice = true
        } else {
            gain = CalibrationStore.lastNormalLevel.map(Calibration.gain(forNormalLevel:)) ?? CalibrationStore.defaultGain
            isCalibratedForCurrentDevice = false
        }
    }

    private func advanceCalibration(raw: Float, at time: TimeInterval) {
        guard var run = calibrationRun else { return }
        run.classifier.feed(sample: raw, at: time)
        let start = run.startTime ?? time
        run.startTime = start
        let elapsed = time - start
        if elapsed >= Calibration.warmup {
            run.samples.append(run.classifier.classificationLevel)
        }

        guard elapsed < Calibration.duration else {
            calibrationRun = nil
            finishCalibration(samples: run.samples)
            return
        }
        let progress = elapsed / Calibration.duration
        if progress - run.lastPublishedProgress >= 0.01 {
            run.lastPublishedProgress = progress
            calibration = .running(progress: progress)
        }
        calibrationRun = run
    }

    private func finishCalibration(samples: [Float]) {
        guard let normal = Calibration.normalLevel(from: samples) else {
            calibration = .failed("We couldn't hear you. Move closer to the mic and try again.")
            return
        }
        gain = Calibration.gain(forNormalLevel: normal)
        CalibrationStore.save(normalLevel: normal, forDevice: currentDeviceID)
        isCalibratedForCurrentDevice = true
        classifier.reset()
        calibration = .succeeded
    }

    // MARK: - Classification (main thread)

    /// `raw` is the noise-cleaned RMS before gain.
    private func handle(raw: Float, at time: TimeInterval) {
        advanceCalibration(raw: raw, at: time)
        // Not clamped: loud input must be able to exceed the red threshold. The classifier clamps for display.
        let sample = raw * gain
        let newLevel = classifier.feed(sample: sample, at: time)
        // Publish the color first so `level` observers read the matching color.
        let colorChanged = newLevel != volumeLevel
        if colorChanged {
            volumeLevel = newLevel
        }
        // Audio arrives ~94×/s, but every `level` change redraws any open window. Publish at most
        // ~20×/s and only for visible changes; classification above still uses every buffer.
        let newDisplayLevel = classifier.classificationLevel
        let dueByTime = lastLevelPublishTime.map { time - $0 >= Self.levelPublishInterval } ?? true
        if colorChanged || (dueByTime && abs(newDisplayLevel - level) >= Self.levelPublishMinChange) {
            level = newDisplayLevel
            lastLevelPublishTime = time
        }

        if let last = lastStatsTime {
            let counted = history.record(
                level: newLevel,
                loudness: classifier.classificationLevel,
                speakerAudioActive: speakerAudioActive,
                dt: min(max(time - last, 0), 0.5),
                day: dayKey,
                hour: hourKey
            )
            if counted { hasUnsavedHistory = true }
        }
        lastStatsTime = time
    }
}

/// Audio-thread state for one tap installation. Never touched from the main thread.
/// Output is noise-cleaned RMS *before* gain; gain is applied on the main thread so calibration can see raw values.
private final class TapProcessor {
    /// Hum and rumble (mains, fans, appliances) live below this; speech energy is mostly above it.
    private let highPassCutoff: Double = 150
    /// Input smoothing time constant in seconds.
    private let smoothingTime: Double = 0.025

    private var filter: HighPassFilter?
    private var filterSampleRate: Double = 0
    private var noiseFloor = NoiseFloorTracker()
    private var smoothedPower: Float = 0
    /// Seconds of audio processed since this tap was installed (the classifier's clock).
    private var streamTime: TimeInterval = 0

    func process(_ buffer: AVAudioPCMBuffer) -> (Float, TimeInterval)? {
        let frameLength = Int(buffer.frameLength)
        let sampleRate = buffer.format.sampleRate
        guard frameLength > 0, sampleRate > 0 else { return nil }

        if filter == nil || filterSampleRate != sampleRate {
            filter = HighPassFilter(cutoff: highPassCutoff, sampleRate: sampleRate)
            filterSampleRate = sampleRate
        }

        var sum: Float = 0
        if buffer.format.commonFormat == .pcmFormatFloat32, let channelData = buffer.floatChannelData?[0] {
            for i in 0..<frameLength {
                let s = filter!.process(channelData[i])
                sum += s * s
            }
        } else if buffer.format.commonFormat == .pcmFormatInt16, let channelData = buffer.int16ChannelData?[0] {
            for i in 0..<frameLength {
                let s = filter!.process(Float(channelData[i]) / 32768.0)
                sum += s * s
            }
        } else {
            return nil
        }
        let power = sum / Float(frameLength)

        let dt = Double(frameLength) / sampleRate
        let alpha = Float(1 - exp(-dt / smoothingTime))
        smoothedPower += alpha * (power - smoothedPower)
        streamTime += dt
        let cleaned = noiseFloor.clean(power: smoothedPower, dt: dt)
        return (cleaned, streamTime)
    }
}
