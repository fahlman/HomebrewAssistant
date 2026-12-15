// The review sheet owns the explicit user action. Only verified completion
// advances the dashboard. Failures keep the current preparation available.
import Foundation

enum SDExportState: Equatable {
    case idle
    case working(SDExportProgress)
    case failed(SDExportError, path: String?)
    case verified

    var isWorking: Bool {
        if case .working = self { return true }
        return false
    }
}

extension SDExportError {
    var message: String {
        switch self {
        case .unavailable: String(localized: "export.error.unavailable")
        case .unsupported: String(localized: "export.error.unsupported")
        case .invalid: String(localized: "export.error.invalid")
        case .conflict: String(localized: "export.error.conflict")
        case .space: String(localized: "export.error.space")
        case .io: String(localized: "export.error.io")
        case .verification: String(localized: "export.error.verification")
        case .cancelled: String(localized: "export.error.cancelled")
        }
    }
}

extension SDExportProgress.Phase {
    var title: String {
        switch self {
        case .checking: String(localized: "export.checking")
        case .copying: String(localized: "export.copying")
        case .verifying: String(localized: "export.verifying")
        }
    }
}
