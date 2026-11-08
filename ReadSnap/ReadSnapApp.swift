//
//  ReadSnapApp.swift
//  ReadSnap
//
//  Created by Chunzhi Zhang on 2026/11/8.
//

import SwiftUI
import SwiftData

@main
struct ReadSnapApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Note.self,
            Thought.self,
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            // 模板工程 Item 模型切换到 Note/Thought 时，旧 store 可能不兼容；清掉后重建
            let url = configuration.url
            try? FileManager.default.removeItem(at: url)
            let wal = URL(fileURLWithPath: url.path + "-wal")
            let shm = URL(fileURLWithPath: url.path + "-shm")
            try? FileManager.default.removeItem(at: wal)
            try? FileManager.default.removeItem(at: shm)

            do {
                return try ModelContainer(for: schema, configurations: [configuration])
            } catch {
                fatalError("Could not create ModelContainer: \(error)")
            }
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
