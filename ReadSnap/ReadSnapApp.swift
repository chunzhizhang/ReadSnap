//
//  ReadSnapApp.swift
//  ReadSnap
//

import SwiftUI
import SwiftData
import ReadSnapKit

@main
struct ReadSnapApp: App {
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
                    Task {
                        await ShareInboxProcessor.processPending(
                            modelContext: sharedModelContainer.mainContext
                        )
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active else { return }
                    Task {
                        await ShareInboxProcessor.processPending(
                            modelContext: sharedModelContainer.mainContext
                        )
                    }
                }
        }
        .modelContainer(sharedModelContainer)
    }
}
