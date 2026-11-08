//
//  ReadSnapApp.swift
//  ReadSnap
//

import SwiftUI
import SwiftData
import ReadSnapKit
import ReadSnapShareSupport

@main
struct ReadSnapApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var pendingVoiceNote: Note?
    @State private var recordingNote: Note?

    private let sharedModelContainer: ModelContainer = {
        do {
            return try Persistence.makeContainer()
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ZStack {
                NoteListView()
                    .preferredColorScheme(.light)

                if recordingNote == nil, let pending = pendingVoiceNote {
                    VoiceDeferBanner(
                        title: pending.displayTitle.isEmpty ? "有一条分享待补录音" : pending.displayTitle,
                        onStart: { recordingNote = pending },
                        onDismiss: {
                            pending.needsInAppVoice = false
                            try? sharedModelContainer.mainContext.save()
                            refreshPendingVoice()
                        }
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(5)
                }

                if let note = recordingNote {
                    InAppVoiceBar(note: note) {
                        recordingNote = nil
                        refreshPendingVoice()
                    }
                    .modelContainer(sharedModelContainer)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(10)
                }
            }
            .animation(.easeOut(duration: 0.2), value: pendingVoiceNote?.id)
            .animation(.easeOut(duration: 0.2), value: recordingNote?.id)
            .onAppear {
                SampleData.seedIfNeeded(context: sharedModelContainer.mainContext)
                Task { await drainInboxAndTranscribe() }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                Task { await drainInboxAndTranscribe() }
            }
        }
        .modelContainer(sharedModelContainer)
    }

    private func drainInboxAndTranscribe() async {
        await ShareInboxProcessor.processPending(
            modelContext: sharedModelContainer.mainContext
        )
        await PendingAudioTranscriptionService.processPending(
            modelContext: sharedModelContainer.mainContext
        )
        refreshPendingVoice()
        for line in ShareInbox.recentDebugLog().suffix(6) {
            print("[ShareDebug] \(line)")
        }
    }

    private func refreshPendingVoice() {
        let descriptor = FetchDescriptor<Note>(
            predicate: #Predicate { $0.needsInAppVoice },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        pendingVoiceNote = try? sharedModelContainer.mainContext.fetch(descriptor).first
    }
}

private struct VoiceDeferBanner: View {
    let title: String
    var onStart: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        VStack {
            Spacer()
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("有一条分享待补录音")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xFAEEDA))
                    Text(title)
                        .font(.system(size: 11))
                        .foregroundStyle(Color(hex: 0xB4B2A9))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Button("忽略") { onDismiss() }
                    .font(.system(size: 12))
                    .foregroundStyle(Color(hex: 0x8A8378))
                Button("开始录音") { onStart() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x1E1C16))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(hex: 0xFAEEDA))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(hex: 0x1E1C16))
                    .shadow(color: .black.opacity(0.28), radius: 12, y: 4)
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
    }
}

private extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}
