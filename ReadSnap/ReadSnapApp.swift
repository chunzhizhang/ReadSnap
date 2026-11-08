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

    private let sharedModelContainer: ModelContainer = {
        do {
            return try Persistence.makeContainer()
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            NoteListView()
                .preferredColorScheme(.light)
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
        for line in ShareInbox.recentDebugLog().suffix(6) {
            print("[ShareDebug] \(line)")
        }
    }
}
