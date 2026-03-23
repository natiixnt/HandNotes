import SwiftUI

/// Floating panel for audio recording and playback controls.
struct AudioRecorderView: View {
    @EnvironmentObject var store: NotebookStore
    @ObservedObject var audioManager: AudioManager
    @Binding var isPresented: Bool

    var body: some View {
        VStack(spacing: 12) {
            // Header
            HStack {
                Image(systemName: "waveform")
                    .foregroundStyle(Color.accentColor)
                Text("Audio")
                    .font(.headline)
                Spacer()
                Button {
                    if audioManager.isRecording {
                        if let result = audioManager.stopRecording() {
                            let recording = AudioRecording(
                                fileName: result.url.lastPathComponent,
                                duration: result.duration
                            )
                            store.addAudioRecording(recording)
                        }
                    }
                    isPresented = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            // Recording controls
            VStack(spacing: 8) {
                if audioManager.isRecording {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(.red)
                            .frame(width: 10, height: 10)
                            .opacity(pulsingOpacity)

                        Text(formatTime(audioManager.recordingTime))
                            .font(.system(.title2, design: .monospaced))
                            .foregroundStyle(.red)

                        Spacer()

                        Button {
                            if let result = audioManager.stopRecording() {
                                let recording = AudioRecording(
                                    fileName: result.url.lastPathComponent,
                                    duration: result.duration
                                )
                                store.addAudioRecording(recording)
                            }
                        } label: {
                            Image(systemName: "stop.circle.fill")
                                .font(.system(size: 36))
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.plain)
                        .help("Stop recording")
                    }
                } else {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Record audio")
                                .font(.callout.weight(.medium))
                            Text("Tap the mic button to start")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            audioManager.startRecording()
                        } label: {
                            Image(systemName: "mic.circle.fill")
                                .font(.system(size: 36))
                                .foregroundStyle(Color.accentColor)
                        }
                        .buttonStyle(.plain)
                        .help("Start recording")
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(audioManager.isRecording
                        ? Color.red.opacity(0.05)
                        : Color.secondary.opacity(0.05))
            )

            // Recordings list
            if let page = store.currentPage, !page.audioRecordings.isEmpty {
                Divider()
                Text("Recordings (\(page.audioRecordings.count))")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(page.audioRecordings) { recording in
                            AudioRecordingRow(
                                recording: recording,
                                audioManager: audioManager,
                                store: store
                            )
                        }
                    }
                }
                .frame(maxHeight: 220)
            } else if !audioManager.isRecording {
                VStack(spacing: 4) {
                    Image(systemName: "waveform.slash")
                        .font(.title2)
                        .foregroundStyle(.tertiary)
                    Text("No recordings on this page")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 12)
            }
        }
        .padding(16)
        .frame(width: 340)
    }

    @State private var pulsePhase = false
    private var pulsingOpacity: Double {
        // Simple pulsing via recording time modulo
        let phase = audioManager.recordingTime.truncatingRemainder(dividingBy: 1.0)
        return phase < 0.5 ? 1.0 : 0.3
    }

    private func formatTime(_ time: TimeInterval) -> String {
        let m = Int(time) / 60
        let s = Int(time) % 60
        let t = Int((time - Double(Int(time))) * 10)
        return String(format: "%02d:%02d.%d", m, s, t)
    }
}

struct AudioRecordingRow: View {
    let recording: AudioRecording
    @ObservedObject var audioManager: AudioManager
    @ObservedObject var store: NotebookStore
    @State private var isTranscribing = false
    @State private var isThisPlaying = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                // Play/pause - track by filename
                Button {
                    if isThisPlaying {
                        audioManager.stopPlayback()
                        isThisPlaying = false
                    } else {
                        audioManager.stopPlayback() // Stop any other
                        audioManager.play(fileName: recording.fileName)
                        isThisPlaying = true
                    }
                } label: {
                    Image(systemName: isThisPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .onChange(of: audioManager.isPlaying) { _, playing in
                    if !playing { isThisPlaying = false }
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(recording.createdAt, style: .time)
                        .font(.callout.weight(.medium))
                    Text(formatDuration(recording.duration))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                // Transcribe button
                if isTranscribing {
                    ProgressView()
                        .scaleEffect(0.7)
                        .frame(width: 20, height: 20)
                } else {
                    Button {
                        isTranscribing = true
                        Task {
                            if let text = await audioManager.transcribe(fileName: recording.fileName) {
                                var updated = recording
                                updated.transcription = text
                                store.updateAudioRecording(updated)
                            }
                            isTranscribing = false
                        }
                    } label: {
                        Image(systemName: recording.transcription != nil ? "text.bubble.fill" : "text.bubble")
                            .foregroundStyle(recording.transcription != nil ? Color.accentColor : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help(recording.transcription != nil ? "Re-transcribe" : "Transcribe")
                }

                // Delete
                Button {
                    audioManager.deleteRecording(fileName: recording.fileName)
                    store.deleteAudioRecording(id: recording.id)
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(.red.opacity(0.7))
                }
                .buttonStyle(.plain)
                .help("Delete recording")
            }

            // Transcription text
            if let transcription = recording.transcription, !transcription.isEmpty {
                Text(transcription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.secondary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.1), lineWidth: 0.5)
        )
    }

    private func formatDuration(_ duration: TimeInterval) -> String {
        let m = Int(duration) / 60
        let s = Int(duration) % 60
        return String(format: "%d:%02d", m, s)
    }
}
