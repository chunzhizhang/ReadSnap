//
//  InAppVoiceBar.swift
//  ReadSnap — 主 App 底部补录音条（扩展麦克风被系统拦截后的降级路径）
//

import SwiftUI
import SwiftData
import ReadSnapKit

struct InAppVoiceBar: View {
    @Bindable var note: Note
    var onFinished: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var voice = VoiceCaptureService()
    @State private var phase: Phase = .recording
    @State private var statusLine = "正在录音 · 点停止即可"
    @State private var errorMessage: String?

    private enum Phase {
        case recording, transcribing, done, failed
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture { /* 挡点击，避免误关 */ }

            VStack(spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(timerText)
                            .font(AppTheme.sans(20, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppTheme.cream)
                        Text(statusLine)
                            .font(AppTheme.sans(11))
                            .foregroundStyle(Color(hex: 0xB4B2A9))
                    }
                    Spacer()
                    Button {
                        Task { await primaryAction() }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(phase == .recording ? Color(hex: 0xA32D2D) : AppTheme.cream)
                                .frame(width: 48, height: 48)
                            if phase == .transcribing {
                                ProgressView().tint(AppTheme.goldInk)
                            } else {
                                Image(systemName: phase == .recording ? "stop.fill" : "checkmark")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(phase == .recording ? .white : AppTheme.goldInk)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(phase == .transcribing || phase == .done)
                }

                HStack {
                    Button("取消") {
                        voice.reset()
                        note.needsInAppVoice = false
                        try? modelContext.save()
                        onFinished()
                    }
                    .font(AppTheme.sans(12))
                    .foregroundStyle(Color(hex: 0xB4B2A9))
                    .disabled(phase == .transcribing)

                    Spacer()
                    Text("本地录音 · 不上传")
                        .font(AppTheme.sans(10))
                        .foregroundStyle(Color(hex: 0x8A8378))
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(AppTheme.sans(11))
                        .foregroundStyle(.red.opacity(0.9))
                }
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(hex: 0x1E1C16))
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .onAppear {
            voice.beginRecording()
            phase = .recording
        }
    }

    private var timerText: String {
        if case .recording(let seconds) = voice.state {
            return String(format: "%02d:%02d", seconds / 60, seconds % 60)
        }
        switch phase {
        case .transcribing: return "转写中"
        case .done: return "完成"
        default: return "00:00"
        }
    }

    private func primaryAction() async {
        if phase == .recording {
            phase = .transcribing
            statusLine = "本地转写中…"
            let text = await voice.stopAndTranscribe()
            if text.isEmpty, case .failed(let msg) = voice.state {
                phase = .failed
                errorMessage = msg
                statusLine = "录音失败"
                return
            }
            if !text.isEmpty {
                note.thoughts.append(Thought(text: text, isVoice: true))
            }
            note.needsInAppVoice = false
            try? modelContext.save()
            phase = .done
            statusLine = "已保存"
            try? await Task.sleep(nanoseconds: 350_000_000)
            onFinished()
        } else if phase == .failed {
            note.needsInAppVoice = false
            try? modelContext.save()
            onFinished()
        }
    }
}
