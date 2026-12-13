//
//  Date+TimeAgo.swift
//  Spawne
//

import Foundation

extension Date {

    // "now", "12m", "3h", "2d"
    var shortTimeAgo: String {
        let seconds = Int(Date().timeIntervalSince(self))

        switch seconds {
        case ..<60:
            return "now"
        case ..<3600:
            return "\(seconds / 60)m"
        case ..<86400:
            return "\(seconds / 3600)h"
        default:
            return "\(seconds / 86400)d"
        }
    }
}
