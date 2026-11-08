//
//  ReadSnapApp.swift
//  ReadSnap
//

import SwiftUI
import SwiftData
import ShiguangKit

@main
struct ReadSnapApp: App {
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
                }
        }
        .modelContainer(sharedModelContainer)
    }
}
