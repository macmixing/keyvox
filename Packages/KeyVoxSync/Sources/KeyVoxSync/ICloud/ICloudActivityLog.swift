import CloudKit
import CoreData
import Foundation
import OSLog

/// Logs what iCloud reports while sync runs: the account's status, and each setup, import and
/// export the sync container runs, with its outcome and any error.
final class ICloudActivityLog: @unchecked Sendable {
    private static let logger = Logger(subsystem: "com.cueit.keyvox.sync", category: "ICloudActivity")

    private var observers: [NSObjectProtocol] = []

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// Logs the account's status now and whenever it changes.
    func watchAccount() {
        Self.logAccountStatus(reason: "start")
        observers.append(NotificationCenter.default.addObserver(
            forName: .CKAccountChanged,
            object: nil,
            queue: nil
        ) { _ in
            Self.logAccountStatus(reason: "changed")
        })
    }

    /// Logs every event the sync container reports until the log is released.
    func watchEvents() {
        observers.append(NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification,
            object: nil,
            queue: nil
        ) { notification in
            guard let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                as? NSPersistentCloudKitContainer.Event else { return }
            Self.log(event)
        })
    }

    private static func logAccountStatus(reason: String) {
        CKContainer(identifier: ICloudContainer.identifier).accountStatus { status, error in
            if let error {
                logger.error("iCloud account status (\(reason)) unavailable: \(String(describing: error))")
            } else {
                logger.notice("iCloud account status (\(reason)): \(describe(status))")
            }
        }
    }

    private static func log(_ event: NSPersistentCloudKitContainer.Event) {
        let type = describe(event.type)
        guard let endDate = event.endDate else {
            logger.debug("iCloud \(type) started")
            return
        }
        let seconds = endDate.timeIntervalSince(event.startDate)
        if event.succeeded {
            logger.debug("iCloud \(type) succeeded in \(seconds) s")
        } else {
            logger.error("iCloud \(type) failed in \(seconds) s: \(event.error.map { String(describing: $0) } ?? "no error given")")
        }
    }

    private static func describe(_ status: CKAccountStatus) -> String {
        switch status {
        case .available: "available"
        case .noAccount: "no account"
        case .restricted: "restricted"
        case .couldNotDetermine: "could not determine"
        case .temporarilyUnavailable: "temporarily unavailable"
        @unknown default: "unknown (\(status.rawValue))"
        }
    }

    private static func describe(_ type: NSPersistentCloudKitContainer.EventType) -> String {
        switch type {
        case .setup: "setup"
        case .import: "import"
        case .export: "export"
        @unknown default: "event (\(type.rawValue))"
        }
    }
}
