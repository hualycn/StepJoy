//
//  Item.swift
//  StepJoy
//
//  Created by 孙华磊 on 2026/9/15.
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
