import Foundation
import SwiftData

public enum Persistence {
    public static func makeContainer() throws -> ModelContainer {
        let schema = Schema([Note.self, Thought.self])

        let storeURL: URL
        if let group = AppGroup.containerURL {
            storeURL = group.appendingPathComponent("Shiguang.store")
        } else {
            // 未开通 App Group 时回退到 App Support，保证主 App 可跑
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
            storeURL = support.appendingPathComponent("Shiguang.store")
        }

        let configuration = ModelConfiguration(schema: schema, url: storeURL)

        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            try? FileManager.default.removeItem(at: storeURL)
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: storeURL.path + "-wal"))
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: storeURL.path + "-shm"))
            return try ModelContainer(for: schema, configurations: [configuration])
        }
    }
}
