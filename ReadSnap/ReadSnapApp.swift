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
    @State private var license = LicenseStore.shared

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
                .environment(license)
                .preferredColorScheme(.light)
                .onAppear {
                    license.start()
                    Note.migrateImagePaths(in: sharedModelContainer.mainContext)
                    SampleData.seedIfNeeded(context: sharedModelContainer.mainContext)
                    refreshNoteCountCache()
                    Task { await drainInbox() }
                }
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active else { return }
                    Task {
                        await license.refresh()
                        await drainInbox()
                    }
                }
        }
        .modelContainer(sharedModelContainer)
    }

    private func drainInbox() async {
        _ = await ShareInboxProcessor.processPending(
            modelContext: sharedModelContainer.mainContext
        )
        refreshNoteCountCache()
        for line in ShareInbox.recentDebugLog().suffix(6) {
            print("[ShareDebug] \(line)")
        }
    }

    private func refreshNoteCountCache() {
        let count = ShareInboxProcessor.countableNoteCount(
            in: sharedModelContainer.mainContext
        )
        license.updateCachedNoteCount(count)
    }
}
