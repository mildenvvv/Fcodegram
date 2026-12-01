import Foundation

public enum FcodegramChatKind: Int, Sendable {
    case privateDM = 0
    case group = 1
    case channel = 2
}

public enum FcodegramGiftSortMode: Int, CaseIterable, Sendable {
    case dateDesc = 0
    case dateAsc = 1
    case numberAsc = 2
    case numberDesc = 3
    case priceDesc = 4
    case uniqueFirst = 5
    case collectionAsc = 6

    public var title: String {
        switch self {
        case .dateDesc: return "Сначала новые"
        case .dateAsc: return "Сначала старые"
        case .numberAsc: return "Номер # ↑"
        case .numberDesc: return "Номер # ↓"
        case .priceDesc: return "Цена / Редкость"
        case .uniqueFirst: return "NFT сверху"
        case .collectionAsc: return "Коллекция"
        }
    }

    public var shortTitle: String {
        switch self {
        case .dateDesc: return "Дата ↓"
        case .dateAsc: return "Дата ↑"
        case .numberAsc: return "№ ↑"
        case .numberDesc: return "№ ↓"
        case .priceDesc: return "Цена"
        case .uniqueFirst: return "NFT"
        case .collectionAsc: return "Колл."
        }
    }
}

public enum FcodegramGiftTypeFilter: Int, Sendable {
    case all = 0
    case collectiblesOnly = 1
    case regularOnly = 2
}

public struct FcodegramDmEditRecord: Codable, Equatable, Sendable {
    public let peerId: Int64
    public let peerName: String
    public let messageId: Int32
    public let oldText: String
    public let newText: String
    public let editedAt: Int32

    public init(peerId: Int64, peerName: String, messageId: Int32, oldText: String, newText: String, editedAt: Int32) {
        self.peerId = peerId
        self.peerName = peerName
        self.messageId = messageId
        self.oldText = oldText
        self.newText = newText
        self.editedAt = editedAt
    }
}

public struct FcodegramShadowBanEntry: Codable, Equatable, Sendable {
    public let peerId: Int64
    public let displayName: String
    public let username: String?
    public let bannedAt: Int32

    public init(peerId: Int64, displayName: String, username: String?, bannedAt: Int32) {
        self.peerId = peerId
        self.displayName = displayName
        self.username = username
        self.bannedAt = bannedAt
    }
}

public struct FcodegramPersistedState: Codable, Sendable {
    public var deletedAtByKey: [String: Int32] = [:]
    public var dmEdits: [FcodegramDmEditRecord] = []
    public var shadowBanned: [Int64: FcodegramShadowBanEntry] = [:]
}

public final class FcodegramStore: @unchecked Sendable {
    public static let shared = FcodegramStore()
    public static let stateDidChangeNotification = Notification.Name("FcodegramStoreStateDidChange")

    private let lock = NSLock()
    private let defaults = UserDefaults.standard
    private var state: FcodegramPersistedState
    private let stateFileURL: URL

    private init() {
        let baseDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let fcDir = baseDir.appendingPathComponent("Fcodegram", isDirectory: true)
        try? FileManager.default.createDirectory(at: fcDir, withIntermediateDirectories: true)
        self.stateFileURL = fcDir.appendingPathComponent("state_v3.json")

        if let data = try? Data(contentsOf: self.stateFileURL),
           let decoded = try? JSONDecoder().decode(FcodegramPersistedState.self, from: data) {
            self.state = decoded
        } else {
            self.state = FcodegramPersistedState()
        }
    }

    private func boolSetting(_ key: String, default defaultValue: Bool) -> Bool {
        if self.defaults.object(forKey: key) == nil {
            return defaultValue
        }
        return self.defaults.bool(forKey: key)
    }

    private func intSetting(_ key: String, default defaultValue: Int) -> Int {
        if self.defaults.object(forKey: key) == nil {
            return defaultValue
        }
        return self.defaults.integer(forKey: key)
    }

    private func saveLocked() {
        let snapshot = self.state
        let url = self.stateFileURL
        DispatchQueue.global(qos: .utility).async {
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: FcodegramStore.stateDidChangeNotification, object: nil)
        }
    }

    // MARK: - Settings
    public var antiDeleteEnabled: Bool {
        get { boolSetting("fc_anti_delete_enabled", default: true) }
        set { defaults.set(newValue, forKey: "fc_anti_delete_enabled") }
    }

    public var antiDeleteGroupWindowMinutes: Int {
        get { max(0, intSetting("fc_anti_delete_group_min", default: 5)) }
        set { defaults.set(max(0, newValue), forKey: "fc_anti_delete_group_min") }
    }

    public var antiDeleteChannels: Bool {
        get { boolSetting("fc_anti_delete_channels", default: true) }
        set { defaults.set(newValue, forKey: "fc_anti_delete_channels") }
    }

    public var antiEditDmEnabled: Bool {
        get { boolSetting("fc_anti_edit_dm", default: true) }
        set { defaults.set(newValue, forKey: "fc_anti_edit_dm") }
    }

    public var saveExpiringMedia: Bool {
        get { boolSetting("fc_save_expiring_media", default: true) }
        set { defaults.set(newValue, forKey: "fc_save_expiring_media") }
    }

    public var blockScreenshotNotification: Bool {
        get { boolSetting("fc_block_screenshot_notify", default: true) }
        set { defaults.set(newValue, forKey: "fc_block_screenshot_notify") }
    }

    public var ghostHideRead: Bool {
        get { boolSetting("fc_ghost_hide_read", default: false) }
        set { defaults.set(newValue, forKey: "fc_ghost_hide_read") }
    }

    public var ghostHideTyping: Bool {
        get { boolSetting("fc_ghost_hide_typing", default: false) }
        set { defaults.set(newValue, forKey: "fc_ghost_hide_typing") }
    }

    public var ghostHideOnline: Bool {
        get { boolSetting("fc_ghost_hide_online", default: false) }
        set { defaults.set(newValue, forKey: "fc_ghost_hide_online") }
    }

    public var ghostHideStoriesRead: Bool {
        get { boolSetting("fc_ghost_hide_stories", default: false) }
        set { defaults.set(newValue, forKey: "fc_ghost_hide_stories") }
    }

    public var hideSponsored: Bool {
        get { boolSetting("fc_hide_sponsored", default: true) }
        set { defaults.set(newValue, forKey: "fc_hide_sponsored") }
    }

    public var hideGiftPremium: Bool {
        get { boolSetting("fc_hide_gift_premium", default: true) }
        set { defaults.set(newValue, forKey: "fc_hide_gift_premium") }
    }

    public var bypassNoForwards: Bool {
        get { boolSetting("fc_bypass_noforwards", default: true) }
        set { defaults.set(newValue, forKey: "fc_bypass_noforwards") }
    }

    public var disableNextChannelSwipe: Bool {
        get { boolSetting("fc_disable_next_channel", default: true) }
        set { defaults.set(newValue, forKey: "fc_disable_next_channel") }
    }

    public var showSecondsInTimestamp: Bool {
        get { boolSetting("fc_show_seconds", default: true) }
        set { defaults.set(newValue, forKey: "fc_show_seconds") }
    }

    public var showPeerIdAndRegDate: Bool {
        get { boolSetting("fc_show_peer_id_reg", default: true) }
        set { defaults.set(newValue, forKey: "fc_show_peer_id_reg") }
    }

    // MARK: - Anti-Delete Rules & Storage
    public func shouldSaveDeleted(kind: FcodegramChatKind, messageTimestamp: Int32, nowTimestamp: Int32 = Int32(Date().timeIntervalSince1970)) -> Bool {
        guard self.antiDeleteEnabled else { return false }
        switch kind {
        case .privateDM:
            return true
        case .group:
            let mins = self.antiDeleteGroupWindowMinutes
            if mins <= 0 { return true }
            let age = Int64(nowTimestamp) - Int64(messageTimestamp)
            return age <= Int64(mins) * 60
        case .channel:
            return self.antiDeleteChannels
        }
    }

    private func deletedKey(peerId: Int64, messageId: Int32) -> String {
        return "\(peerId):\(messageId)"
    }

    public func markDeleted(peerId: Int64, messageId: Int32, deletedAt: Int32 = Int32(Date().timeIntervalSince1970)) {
        let key = deletedKey(peerId: peerId, messageId: messageId)
        lock.lock()
        if state.deletedAtByKey[key] == nil {
            state.deletedAtByKey[key] = deletedAt
            saveLocked()
        }
        lock.unlock()
    }

    public func isMarkedDeleted(peerId: Int64, messageId: Int32) -> Bool {
        let key = deletedKey(peerId: peerId, messageId: messageId)
        lock.lock()
        let exists = state.deletedAtByKey[key] != nil
        lock.unlock()
        return exists
    }

    public func deletedTimestamp(peerId: Int64, messageId: Int32) -> Int32? {
        let key = deletedKey(peerId: peerId, messageId: messageId)
        lock.lock()
        let value = state.deletedAtByKey[key]
        lock.unlock()
        return value
    }

    public func unmarkDeleted(peerId: Int64, messageId: Int32) {
        let key = deletedKey(peerId: peerId, messageId: messageId)
        lock.lock()
        if state.deletedAtByKey.removeValue(forKey: key) != nil {
            saveLocked()
        }
        lock.unlock()
    }

    public func clearDeletedMessages(forPeerId peerId: Int64) -> [Int32] {
        let prefix = "\(peerId):"
        var removedIds: [Int32] = []
        lock.lock()
        for key in Array(state.deletedAtByKey.keys) where key.hasPrefix(prefix) {
            if let idPart = Int32(key.dropFirst(prefix.count)) {
                removedIds.append(idPart)
            }
            state.deletedAtByKey.removeValue(forKey: key)
        }
        if !removedIds.isEmpty {
            saveLocked()
        }
        lock.unlock()
        return removedIds
    }

    public func clearAllDeletedMessages() -> [(peerId: Int64, messageId: Int32)] {
        var removed: [(Int64, Int32)] = []
        lock.lock()
        for key in state.deletedAtByKey.keys {
            let parts = key.split(separator: ":")
            if parts.count == 2, let pid = Int64(parts[0]), let mid = Int32(parts[1]) {
                removed.append((pid, mid))
            }
        }
        state.deletedAtByKey.removeAll()
        saveLocked()
        lock.unlock()
        return removed
    }

    public func deletedMessagesCount() -> Int {
        lock.lock()
        let c = state.deletedAtByKey.count
        lock.unlock()
        return c
    }

    public func formatDeletedTooltip(peerId: Int64, messageId: Int32) -> String {
        guard let ts = deletedTimestamp(peerId: peerId, messageId: messageId) else {
            return "Удалено"
        }
        let date = Date(timeIntervalSince1970: TimeInterval(ts))
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "ru_RU")
        fmt.dateFormat = "HH:mm:ss (dd.MM.yyyy)"
        return "Удалено в \(fmt.string(from: date))"
    }

    // MARK: - DM Edit History
    public func recordDmEdit(peerId: Int64, peerName: String, messageId: Int32, oldText: String, newText: String, editedAt: Int32 = Int32(Date().timeIntervalSince1970)) {
        guard self.antiEditDmEnabled else { return }
        let trimmedOld = oldText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedOld.isEmpty, oldText != newText else { return }
        let rec = FcodegramDmEditRecord(
            peerId: peerId,
            peerName: peerName,
            messageId: messageId,
            oldText: oldText,
            newText: newText,
            editedAt: editedAt
        )
        lock.lock()
        state.dmEdits.insert(rec, at: 0)
        if state.dmEdits.count > 300 {
            state.dmEdits.removeLast(state.dmEdits.count - 300)
        }
        saveLocked()
        lock.unlock()
    }

    public func recentDmEdits() -> [FcodegramDmEditRecord] {
        lock.lock()
        let copy = state.dmEdits
        lock.unlock()
        return copy
    }

    public func clearDmEdits() {
        lock.lock()
        state.dmEdits.removeAll()
        saveLocked()
        lock.unlock()
    }

    // MARK: - Shadow Ban
    public func isShadowBanned(_ peerId: Int64) -> Bool {
        lock.lock()
        let banned = state.shadowBanned[peerId] != nil
        lock.unlock()
        return banned
    }

    public func toggleShadowBan(peerId: Int64, displayName: String, username: String?) -> Bool {
        lock.lock()
        let nowBanned: Bool
        if state.shadowBanned[peerId] != nil {
            state.shadowBanned.removeValue(forKey: peerId)
            nowBanned = false
        } else {
            state.shadowBanned[peerId] = FcodegramShadowBanEntry(
                peerId: peerId,
                displayName: displayName,
                username: username,
                bannedAt: Int32(Date().timeIntervalSince1970)
            )
            nowBanned = true
        }
        saveLocked()
        lock.unlock()
        return nowBanned
    }

    public func removeShadowBan(_ peerId: Int64) {
        lock.lock()
        if state.shadowBanned.removeValue(forKey: peerId) != nil {
            saveLocked()
        }
        lock.unlock()
    }

    public func shadowBannedEntries() -> [FcodegramShadowBanEntry] {
        lock.lock()
        let list = Array(state.shadowBanned.values).sorted { $0.bannedAt > $1.bannedAt }
        lock.unlock()
        return list
    }

    // MARK: - Helpers
    public static func extractNftSlug(from text: String) -> String? {
        let lower = text.lowercased()
        guard let range = lower.range(of: "t.me/nft/") else { return nil }
        let suffix = text[range.upperBound...]
        var result = ""
        for ch in suffix {
            if ch.isLetter || ch.isNumber || ch == "-" || ch == "_" {
                result.append(ch)
            } else {
                break
            }
        }
        return result.isEmpty ? nil : result
    }

    public static func estimateRegistrationDate(userId: Int64) -> String {
        let milestones: [(Int64, String)] = [
            (2768409, "2013"),
            (7679610, "2014"),
            (31538088, "2015"),
            (100000000, "2016"),
            (300000000, "2017"),
            (550000000, "2018"),
            (800000000, "2019"),
            (1100000000, "2020"),
            (1600000000, "2021"),
            (5100000000, "2022"),
            (5900000000, "2023"),
            (6800000000, "2024"),
            (7600000000, "2025"),
        ]
        for (bound, label) in milestones {
            if userId < bound {
                return "~\(label)"
            }
        }
        return "~2026"
    }
}
