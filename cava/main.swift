// nekozame-cava: cava on the bar, from what macOS is playing.
// it listens through a macOS audio tap: a read-only copy of the system's output.
// nothing about your audio changes (no virtual device, no routing, same output,
// same sample rate), and the tap's private device doesn't show up anywhere.
// the samples go to cava, and cava's bars go to SketchyBar's cava.1 to cava.14 items.
import AudioToolbox
import CoreAudio
import Foundation

func fail(_ msg: String, _ err: OSStatus = 0) -> Never {
    FileHandle.standardError.write("nekozame-cava: \(msg) (\(err))\n".data(using: .utf8)!)
    exit(1)
}

// the tap: every process, mixed to stereo, left audible
let tapDesc = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
tapDesc.uuid = UUID()
tapDesc.isPrivate = true
tapDesc.muteBehavior = .unmuted
var tapID = AudioObjectID(kAudioObjectUnknown)
var err = AudioHardwareCreateProcessTap(tapDesc, &tapID)
guard err == noErr else { fail("no audio tap: allow it in System Settings → Privacy & Security → Audio Recording", err) }

var addr = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat,
                                      mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
var asbd = AudioStreamBasicDescription()
var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
err = AudioObjectGetPropertyData(tapID, &addr, 0, nil, &size, &asbd)
guard err == noErr else { fail("can't read the tap's format", err) }
let rate = Int(asbd.mSampleRate)
let channels = Int(asbd.mChannelsPerFrame)
let interleaved = asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0

// a private aggregate device holding just the tap: how the tap gets read
let aggDesc: [String: Any] = [
    kAudioAggregateDeviceNameKey: "nekozame-cava",
    kAudioAggregateDeviceUIDKey: UUID().uuidString,
    kAudioAggregateDeviceIsPrivateKey: true,
    kAudioAggregateDeviceTapAutoStartKey: true,
    kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: tapDesc.uuid.uuidString]],
]
var aggID = AudioObjectID(kAudioObjectUnknown)
err = AudioHardwareCreateAggregateDevice(aggDesc as CFDictionary, &aggID)
guard err == noErr else { fail("can't open the tap", err) }

// cava, with the nekozame theme's settings: 16-bit stereo in, numbers 0-7 out
let conf = FileManager.default.temporaryDirectory.appendingPathComponent("nekozame-cava.conf")
try! """
[general]
bars = \(barCount)
framerate = 20
autosens = 1
[input]
method = fifo
source = /dev/stdin
sample_rate = \(rate)
sample_bits = 16
[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 7
bar_delimiter = 0
frame_delimiter = 10
""".write(to: conf, atomically: true, encoding: .utf8)

let cava = Process()
cava.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/cava")
cava.arguments = ["-p", conf.path]
let toCava = Pipe(), fromCava = Pipe()
cava.standardInput = toCava
cava.standardOutput = fromCava
cava.terminationHandler = { _ in exit(1) }  // launchd starts it all again
try! cava.run()
let cavaIn = toCava.fileHandleForWriting

// samples: float from the tap → 16-bit stereo for cava, off the audio thread
let feed = DispatchQueue(label: "feed")
var pending = 0
var procID: AudioDeviceIOProcID?
err = AudioDeviceCreateIOProcIDWithBlock(&procID, aggID, nil) { _, input, _, _, _ in
    let abl = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
    guard let first = abl.first, let p0 = first.mData else { return }
    var out: [Int16]
    if interleaved {
        let n = Int(first.mDataByteSize) / 4 / channels
        let f = p0.assumingMemoryBound(to: Float.self)
        out = [Int16](repeating: 0, count: n * 2)
        for i in 0..<n {
            out[2 * i] = Int16(max(-1, min(1, f[i * channels])) * 32767)
            out[2 * i + 1] = Int16(max(-1, min(1, f[i * channels + min(1, channels - 1)])) * 32767)
        }
    } else {
        let n = Int(first.mDataByteSize) / 4
        let l = p0.assumingMemoryBound(to: Float.self)
        let r = (abl.count > 1 ? abl[1].mData! : p0).assumingMemoryBound(to: Float.self)
        out = [Int16](repeating: 0, count: n * 2)
        for i in 0..<n {
            out[2 * i] = Int16(max(-1, min(1, l[i])) * 32767)
            out[2 * i + 1] = Int16(max(-1, min(1, r[i])) * 32767)
        }
    }
    let data = out.withUnsafeBufferPointer { Data(buffer: $0) }
    feed.async {
        if pending > 8 { return }  // cava is behind: skip a little, never block audio
        pending += 1
        cavaIn.write(data)
        pending -= 1
    }
}
guard err == noErr, let procID else { fail("can't read the tap", err) }
err = AudioDeviceStart(aggID, procID)
guard err == noErr else { fail("can't start the tap", err) }

// cava's bars → the bar, as ▁▂▃▄▅▆▇█; hidden after a second of silence
let blocks = Array("▁▂▃▄▅▆▇█")
// the bars' colors, left to right: a gradient through the transfeminine flag's stripes, as in
// nekozame-theme's cava. every bar gets its own blended color
let flag: [[Double]] = [[0x73, 0xde, 0xff], [0xff, 0xe2, 0xee], [0xff, 0xb5, 0xd6], [0xff, 0x8d, 0xc0],
                        [0xff, 0xb5, 0xd6], [0xff, 0xe2, 0xee], [0x73, 0xde, 0xff]]
let barCount = 14
let colors: [String] = (0..<barCount).map { i in
    let t = Double(i) / Double(barCount - 1) * Double(flag.count - 1)
    let k = min(Int(t), flag.count - 2), f = t - Double(k)
    return (0..<3).map { String(format: "%02x", Int((flag[k][$0] + (flag[k + 1][$0] - flag[k][$0]) * f).rounded())) }.joined()
}
var quietFrames = 0
var shown = true
func bar(_ args: [String]) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/sketchybar")
    p.arguments = args
    try? p.run()
}
// the same bars for tmux: set as its @nekozame_cava option, which nekozame-theme's tmux
// theme shows on the status bar, and the bar redrawn, a few times a second while there's
// sound (tmux has no server running: nothing happens)
var lastTmux = Date.distantPast
func tmux(_ bars: String) {
    guard Date().timeIntervalSince(lastTmux) >= 0.2 || bars.isEmpty else { return }
    lastTmux = Date()
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    // -N: never start a tmux server (one from here would have this agent's environment)
    p.arguments = ["-c", "T='/opt/homebrew/bin/tmux -N'; $T set -g @nekozame_cava \"$1\" 2>/dev/null || exit 0; "
                   + "for c in $($T list-clients -F '#{client_name}'); do $T refresh-client -S -t \"$c\"; done", "sh", bars]
    try? p.run()
}

var buffered = Data()
fromCava.fileHandleForReading.readabilityHandler = { h in
    buffered.append(h.availableData)
    while let nl = buffered.firstIndex(of: 10) {
        let line = buffered[buffered.startIndex..<nl]
        buffered.removeSubrange(buffered.startIndex...nl)
        let levels = line.compactMap { $0 >= 48 && $0 <= 55 ? Int($0 - 48) : nil }
        if levels.allSatisfy({ $0 == 0 }) {
            quietFrames += 1
            if quietFrames == 20 && shown { shown = false; bar(["--set", "/cava\\..*/", "drawing=off"]); tmux("") }
            continue
        }
        quietFrames = 0
        shown = true
        let bars = levels.map { blocks[$0] }
        // the bar's items cava.1 to cava.14 hold one bar each and are given their color here;
        // tmux gets the colors written into the text
        var args = ["--set", "/cava\\..*/", "drawing=on"], styled = ""
        for (i, block) in bars.prefix(barCount).enumerated() {
            args += ["--set", "cava.\(i + 1)", "label=\(block)", "label.color=0xff" + colors[i]]
            styled += "#[fg=#\(colors[i])]\(block)"
        }
        bar(args)
        tmux(styled)
    }
}

signal(SIGTERM) { _ in exit(0) }
RunLoop.main.run()
