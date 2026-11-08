//
//  ContentView.swift
//  ReadSnap
//

import SwiftUI
import SwiftData
import ShiguangKit

struct ContentView: View {
    var body: some View {
        NoteListView()
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Note.self, Thought.self], inMemory: true)
}
