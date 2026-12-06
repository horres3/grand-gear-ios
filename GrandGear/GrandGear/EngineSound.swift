import AVFoundation
import GrandGearSim

final class EngineSound {
    private static let base = 0.35
    private static let throttleGain = 0.45
    private static let shiftDuck = 0.45
    private static let limiterPeriodS = 0.09
    private static let limiterOpenS = 0.05
    private static let limiterDuck = 0.2
    private static let throttleFollowS = 0.15

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var speeds: [AVAudioUnitVarispeed] = []
    private var buffers: [AVAudioPCMBuffer] = []
    private var mix: EngineMix
    private var throttle = 0.0
    private var limiterClock = 0.0

    init(folder: URL, profile: String, redlineRpm: Double) throws {
        mix = EngineMix(redlineRpm: redlineRpm)
        try AVAudioSession.sharedInstance().setCategory(.ambient)
        try AVAudioSession.sharedInstance().setActive(true)
        for band in ["low", "mid", "high"] {
            let name = "\(profile)_\(band).caf"
            let buffer: AVAudioPCMBuffer
            do {
                let file = try AVAudioFile(forReading: folder.appendingPathComponent(name))
                guard let made = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else {
                    throw SimError("no memory for the samples")
                }
                try file.read(into: made)
                buffer = made
            } catch {
                throw SimError("cannot load engine sound \(name): \(error.localizedDescription)")
            }
            let player = AVAudioPlayerNode()
            let speed = AVAudioUnitVarispeed()
            engine.attach(player)
            engine.attach(speed)
            engine.connect(player, to: speed, format: buffer.format)
            engine.connect(speed, to: engine.mainMixerNode, format: buffer.format)
            player.volume = 0
            players.append(player)
            speeds.append(speed)
            buffers.append(buffer)
        }
        try start()
    }

    static func resumes(after note: Notification) -> Bool {
        note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt != AVAudioSession.InterruptionType.began.rawValue
    }

    private func start() throws {
        try engine.start()
        for (player, buffer) in zip(players, buffers) {
            player.stop()
            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()
        }
    }

    func update(rpm: Double, throttleTarget: Double, delta: Double, limiter: Bool, shifting: Bool) {
        guard engine.isRunning else { return }
        throttle += (throttleTarget - throttle) * Swift.min(1, delta / EngineSound.throttleFollowS)
        limiterClock = limiter ? (limiterClock + delta).truncatingRemainder(dividingBy: EngineSound.limiterPeriodS) : 0
        var volume = EngineSound.base + EngineSound.throttleGain * throttle
        if shifting { volume *= EngineSound.shiftDuck }
        if limiter && limiterClock > EngineSound.limiterOpenS { volume *= EngineSound.limiterDuck }
        mix.at(rpm: rpm)
        for i in players.indices {
            players[i].volume = Float(volume * mix.weights[i])
            speeds[i].rate = Float(mix.pitches[i])
        }
    }

    func pause() {
        engine.pause()
    }

    func resume() throws {
        guard !engine.isRunning else { return }
        try AVAudioSession.sharedInstance().setActive(true)
        try start()
    }
}
