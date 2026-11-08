//
//  ContentView.swift
//  ReadSnap
//
//  入口已迁至 NoteListView；保留此文件以免打断旧 Preview 引用。
//

import SwiftUI
import SwiftData

struct ContentView: View {
    var body: some View {
        NoteListView()
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Note.self, Thought.self], inMemory: true)
}
