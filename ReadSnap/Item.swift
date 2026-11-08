//
//  Item.swift
//  ReadSnap
//
//  Created by Chunzhi Zhang on 2026/11/8.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
