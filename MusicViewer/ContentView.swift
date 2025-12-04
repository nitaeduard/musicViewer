//
//  ContentView.swift
//  MusicViewer
//
//  Created by Eduard Nita on 25/09/2025.
//

import Accelerate
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Main SwiftUI View

struct AudioSpectrogramView: View {
    @StateObject private var audioManager = AudioManager()
    @State private var showingFilePicker = false
    @State private var displayMode: SpectrogramDisplayMode = .bars

    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // Status Section
                VStack(spacing: 10) {
                    Text(audioManager.statusMessage)
                        .foregroundColor(audioManager.isPlaying ? .green : .primary)
                        .font(.headline)

                    if let fileName = audioManager.currentFileName {
                        Text("Playing: \(fileName)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding()
                .background(Color.gray)
                .cornerRadius(10)

                // Spectrogram View
                SpectrogramCanvasView(
                    spectrumData: audioManager.currentSpectrum,
                    spectrogramHistory: audioManager.spectrogramHistory,
                    displayMode: displayMode
                )
                .frame(height: 300)
                .background(Color.black)
                .cornerRadius(10)
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        displayMode = displayMode == .bars ? .waterfall : .bars
                    }
                }
                .overlay(
                    Text("Tap to toggle view mode")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.7))
                        .padding(8)
                        .background(Color.black.opacity(0.5))
                        .cornerRadius(5),
                    alignment: .topTrailing
                )

                // Progress Section
                VStack(spacing: 15) {
                    // Time Display
                    HStack {
                        Text(audioManager.currentTimeString)
                            .font(.system(.body, design: .monospaced))
                        Spacer()
                        Text(audioManager.durationString)
                            .font(.system(.body, design: .monospaced))
                    }
                    .foregroundColor(.secondary)

                    // Progress Slider
                    Slider(
                        value: Binding(
                            get: { audioManager.progress },
                            set: { audioManager.seekToProgress($0) }
                        ),
                        in: 0 ... 1
                    )
                    .disabled(!audioManager.hasAudioFile)
                    .accentColor(.blue)
                }
                .padding(.horizontal)

                // Control Buttons
                HStack(spacing: 30) {
                    Button(action: { audioManager.play() }) {
                        Image(systemName: "play.fill")
                            .font(.title2)
                            .frame(width: 50, height: 50)
                            .background(audioManager.canPlay ? Color.green : Color.gray)
                            .foregroundColor(.white)
                            .clipShape(Circle())
                    }
                    .disabled(!audioManager.canPlay)

                    Button(action: { audioManager.pause() }) {
                        Image(systemName: "pause.fill")
                            .font(.title2)
                            .frame(width: 50, height: 50)
                            .background(audioManager.canPause ? Color.orange : Color.gray)
                            .foregroundColor(.white)
                            .clipShape(Circle())
                    }
                    .disabled(!audioManager.canPause)

                    Button(action: { audioManager.stop() }) {
                        Image(systemName: "stop.fill")
                            .font(.title2)
                            .frame(width: 50, height: 50)
                            .background(audioManager.hasAudioFile ? Color.red : Color.gray)
                            .foregroundColor(.white)
                            .clipShape(Circle())
                    }
                    .disabled(!audioManager.hasAudioFile)
                }
                .padding()

                // Load File Button
                Button(action: { showingFilePicker = true }) {
                    HStack {
                        Image(systemName: "folder.badge.plus")
                        Text("Load Audio File")
                    }
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.blue)
                    .cornerRadius(10)
                }

                Spacer()
            }
            .padding()
            .navigationTitle("Audio Spectrogram")
            .navigationBarTitleDisplayMode(.inline)
        }
        .fileImporter(
            isPresented: $showingFilePicker,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case let .success(urls):
                if let url = urls.first {
                    audioManager.loadAudioFile(from: url)
                }
            case let .failure(error):
                print("File picker error: \(error.localizedDescription)")
            }
        }
        .onAppear {
            audioManager.setup()
        }
        .onDisappear {
            audioManager.cleanup()
        }
    }
}

// MARK: - Spectrogram Display Mode

enum SpectrogramDisplayMode {
    case bars
    case waterfall
}

// MARK: - SwiftUI Canvas-based Spectrogram View

struct SpectrogramCanvasView: View {
    let spectrumData: [Float]
    let spectrogramHistory: [[Float]]
    let displayMode: SpectrogramDisplayMode

    var body: some View {
        Canvas { context, size in
            // Clear background
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.gray))

            switch displayMode {
            case .bars:
                drawSpectrumBars(context: context, size: size)
            case .waterfall:
                drawWaterfallSpectrogram(context: context, size: size)
            }
        }
        .drawingGroup() // Optimize for frequent redraws
    }

    private func drawSpectrumBars(context: GraphicsContext, size: CGSize) {
        guard !spectrumData.isEmpty else { return }

        let barWidth = size.width / CGFloat(spectrumData.count)
        let heightScale = size.height / 100.0

        for (index, magnitude) in spectrumData.enumerated() {
            let normalizedMagnitude = max(0, magnitude + 80) // Normalize dB (-80 to 0 dB range)
            let barHeight = max(1.0, CGFloat(normalizedMagnitude) * heightScale) /// 80.0)
            let x = CGFloat(index) * barWidth
            let y = size.height - barHeight

            // Color based on frequency and amplitude
            let hue = Double(index) / Double(spectrumData.count) * 0.7 // Red to blue
            let brightness = min(1.0, Double(normalizedMagnitude) / 40.0 + 0.3)
            let color = Color(hue: hue, saturation: 0.8, brightness: brightness, opacity: 0.9)

            let barRect = CGRect(x: x, y: y, width: max(1, barWidth - 1), height: barHeight)
            context.fill(Path(barRect), with: .color(color))
        }
    }

    private func drawWaterfallSpectrogram(context: GraphicsContext, size: CGSize) {
        guard !spectrogramHistory.isEmpty else { return }

        let timeSliceHeight = size.height / CGFloat(spectrogramHistory.count)
        let freqBinWidth = size.width / CGFloat(spectrogramHistory[0].count)

        for (timeIndex, spectrumSlice) in spectrogramHistory.enumerated() {
            let y = size.height - CGFloat(timeIndex + 1) * timeSliceHeight

            for (freqIndex, magnitude) in spectrumSlice.enumerated() {
                let x = CGFloat(freqIndex) * freqBinWidth
                let normalizedMagnitude = max(0, magnitude + 80) / 80.0

                let intensity = normalizedMagnitude
                let color = Color(
                    red: Double(intensity),
                    green: Double(intensity) * 0.5,
                    blue: 1.0 - Double(intensity)
                )

                let pixelRect = CGRect(x: x, y: y, width: freqBinWidth, height: timeSliceHeight)
                context.fill(Path(pixelRect), with: .color(color))
            }
        }
    }
}

// MARK: - Audio Manager (ObservableObject)

class AudioManager: ObservableObject {
    // MARK: - Published Properties

    @Published var statusMessage = "Ready to load audio file"
    @Published var currentSpectrum: [Float] = []
    @Published var spectrogramHistory: [[Float]] = []
    @Published var isPlaying = false
    @Published var progress: Double = 0.0
    @Published var currentTimeString = "0:00"
    @Published var durationString = "0:00"
    @Published var hasAudioFile = false
    @Published var currentFileName: String?

    // MARK: - Computed Properties

    var canPlay: Bool { hasAudioFile && !isPlaying }
    var canPause: Bool { hasAudioFile && isPlaying }

    // MARK: - Private Properties

    private var audioEngine = AVAudioEngine()
    private var playerNode = AVAudioPlayerNode()
    private var audioFile: AVAudioFile?

    // FFT Properties
    private let fftSize = 512 // 1024
    private var fftSetup: vDSP_DFT_Setup?
    private var window: [Float] = []
    private var realBuffer: [Float] = []
    private var imagBuffer: [Float] = []
    private var magnitudes: [Float] = []

    // Playback tracking
    private var currentFrame: AVAudioFramePosition = 0
    private var playbackTimer: Timer?
    private let maxHistoryCount = 100

    // MARK: - Initialization

    init() {
        setupFFT()
    }

    deinit {
        cleanup()
    }

    // MARK: - Public Methods

    func setup() {
        setupAudio()
        loadDefaultAudio()
    }

    func cleanup() {
        stop()
        audioEngine.stop()
        audioEngine.mainMixerNode.removeTap(onBus: 0)
        playbackTimer?.invalidate()

        if let setup = fftSetup {
            vDSP_DFT_DestroySetup(setup)
        }
    }

    private func loadDefaultAudio() {
        if let audioFileURL = Bundle.main.url(forResource: "song", withExtension: "mp3") {
            loadAudioFile(from: audioFileURL)
        } else {
            statusMessage = "No audio file found. Tap 'Load File' to select one."
        }
    }

    func loadAudioFile(from url: URL) {
        // Access security scoped resource
        guard url.startAccessingSecurityScopedResource() else {
            DispatchQueue.main.async {
                self.statusMessage = "Failed to access file"
            }
            return
        }

        defer { url.stopAccessingSecurityScopedResource() }

        do {
            audioFile = try AVAudioFile(forReading: url)
            guard let audioFile = audioFile else { return }

            DispatchQueue.main.async {
                self.hasAudioFile = true
                self.currentFileName = url.lastPathComponent
                self.statusMessage = "Loaded: \(url.lastPathComponent)"

                // Update duration
                let duration = Double(audioFile.length) / audioFile.fileFormat.sampleRate
                self.durationString = self.formatTime(duration)
                self.currentTimeString = "0:00"
                self.progress = 0.0
            }

        } catch {
            DispatchQueue.main.async {
                self.statusMessage = "Failed to load: \(error.localizedDescription)"
                self.hasAudioFile = false
                self.currentFileName = nil
            }
        }
    }

    func play() {
        guard let audioFile = audioFile, !isPlaying else { return }

        let startFrame = AVAudioFramePosition(progress * Double(audioFile.length))
        let frameCount = AVAudioFrameCount(audioFile.length - startFrame)

        guard frameCount > 0 else { return }

        playerNode.scheduleSegment(audioFile,
                                   startingFrame: startFrame,
                                   frameCount: frameCount,
                                   at: nil) { [weak self] in
            DispatchQueue.main.async {
                self?.playbackFinished()
            }
        }

        playerNode.play()
        currentFrame = startFrame
        isPlaying = true
        statusMessage = "Playing..."

        startProgressTimer()
    }

    func pause() {
        guard isPlaying else { return }

        playerNode.pause()
        isPlaying = false
        statusMessage = "Paused"

        stopProgressTimer()
    }

    func stop() {
        playerNode.stop()
        isPlaying = false
        currentFrame = 0
        progress = 0.0
        currentTimeString = "0:00"
        statusMessage = hasAudioFile ? "Stopped" : "Ready to load audio file"

        stopProgressTimer()

        // Clear spectrogram data
        currentSpectrum = []
        spectrogramHistory = []
    }

    func seekToProgress(_ newProgress: Double) {
        guard let audioFile = audioFile else { return }

        let wasPlaying = isPlaying
        if wasPlaying {
            pause()
        }

        progress = newProgress
        currentFrame = AVAudioFramePosition(newProgress * Double(audioFile.length))

        let currentTime = newProgress * Double(audioFile.length) / audioFile.fileFormat.sampleRate
        currentTimeString = formatTime(currentTime)

        if wasPlaying {
            play()
        }
    }

    // MARK: - Private Methods

    private func setupAudio() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playback, mode: .default, options: [])
            try audioSession.setActive(true)

            setupAudioEngine()

        } catch {
            DispatchQueue.main.async {
                self.statusMessage = "Audio setup failed: \(error.localizedDescription)"
            }
        }
    }

    private func setupAudioEngine() {
        audioEngine.attach(playerNode)

        let mainMixer = audioEngine.mainMixerNode
        let outputNode = audioEngine.outputNode
        let format = outputNode.inputFormat(forBus: 0)

        audioEngine.connect(playerNode, to: mainMixer, format: nil)
        audioEngine.connect(mainMixer, to: outputNode, format: format)

        // Install tap for spectrogram analysis
        mainMixer.installTap(
            onBus: 0,
            bufferSize: AVAudioFrameCount(fftSize),
            format: format
        ) { [weak self] buffer, _ in
            self?.processAudioBuffer(buffer)
        }

        do {
            try audioEngine.start()
        } catch {
            DispatchQueue.main.async {
                self.statusMessage = "Failed to start audio engine: \(error.localizedDescription)"
            }
        }
    }

    private func setupFFT() {
         fftSetup = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(fftSize), .FORWARD)

//        let setup = try? vDSP.DiscreteFourierTransform(count: fftSize, direction: .forward, transformType: .complexReal, ofType: Float.self)

        realBuffer = Array(repeating: 0.0, count: fftSize)
        imagBuffer = Array(repeating: 0.0, count: fftSize)
        magnitudes = Array(repeating: 0.0, count: fftSize / 2)

        window = vDSP.window(ofType: Float.self,
                             usingSequence: .hanningDenormalized,
                             count: fftSize,
                             isHalfWindow: false)
    }

    private func processAudioBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData?[0],
              let fftSetup = fftSetup,
              isPlaying else { return }

        let frameCount = Int(buffer.frameLength)
        guard frameCount >= fftSize else {
            print("frameCount >= fftSize")
            return
        }

        // Apply window function
        vDSP_vmul(channelData, 1, window, 1, &realBuffer, 1, vDSP_Length(fftSize))

        // Clear imaginary buffer
        vDSP_vclr(&imagBuffer, 1, vDSP_Length(fftSize))

        // Perform FFT
        vDSP_DFT_Execute(fftSetup, &realBuffer, &imagBuffer, &realBuffer, &imagBuffer)

        // Calculate magnitudes
        for i in 0 ..< (fftSize / 2) {
            let real = realBuffer[i]
            let imag = imagBuffer[i]
            magnitudes[i] = sqrt(real * real + imag * imag)
        }

        // Convert to dB scale
        var logMagnitudes = [Float](repeating: 0.0, count: fftSize / 2)
        var one: Float = 1.0
        vDSP_vdbcon(
            magnitudes, // input
            1, // distance between the elements in the input vector.
            &one, // The zero reference that the function uses for the conversion.
            &logMagnitudes, // The output vector.
            1, // The distance between the elements in the output vector.
            vDSP_Length(fftSize / 2), // The number of elements that the function processes.
            0 // Set to 0 to specify power or 1 to specify amplitude
        )

        // Update UI on main thread
        DispatchQueue.main.async {
            self.currentSpectrum = logMagnitudes

            // Add to history for waterfall display
            self.spectrogramHistory.append(logMagnitudes)
            if self.spectrogramHistory.count > self.maxHistoryCount {
                self.spectrogramHistory.removeFirst()
            }
        }
    }

    private func startProgressTimer() {
        stopProgressTimer()
        playbackTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.updateProgress()
        }
    }

    private func stopProgressTimer() {
        playbackTimer?.invalidate()
        playbackTimer = nil
    }

    private func updateProgress() {
        guard let audioFile = audioFile, isPlaying else { return }

        if let nodeTime = playerNode.lastRenderTime,
           let playerTime = playerNode.playerTime(forNodeTime: nodeTime) {
            let currentSeconds = Double(currentFrame + playerTime.sampleTime) / audioFile.fileFormat.sampleRate
            let duration = Double(audioFile.length) / audioFile.fileFormat.sampleRate

            progress = min(1.0, currentSeconds / duration)
            currentTimeString = formatTime(currentSeconds)

            // Check if playback finished
            if currentSeconds >= duration {
                playbackFinished()
            }
        }
    }

    private func playbackFinished() {
        isPlaying = false
        statusMessage = "Playback finished"
        stopProgressTimer()
    }

    private func formatTime(_ seconds: Double) -> String {
        let minutes = Int(seconds) / 60
        let seconds = Int(seconds) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

// MARK: - Content View (App Entry Point)

struct ContentView: View {
    var body: some View {
        AudioSpectrogramView()
    }
}

// MARK: - Preview

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
