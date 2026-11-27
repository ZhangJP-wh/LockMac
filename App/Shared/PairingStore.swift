import Foundation

/// Token shared by the Watch app and its control. The token can only ask the Mac to lock.
enum PairingStore {
    static let appGroupID = "group.wh.zhangjp.lockmini"

    private static var suite: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }

    static var token: Data? {
        get { readToken() }
        set { writeToken(newValue) }
    }

    static var macName: String {
        get {
            suite?.string(forKey: "macName")
                ?? UserDefaults.standard.string(forKey: "macName")
                ?? ""
        }
        set {
            suite?.set(newValue, forKey: "macName")
            UserDefaults.standard.set(newValue, forKey: "macName")
        }
    }

    static var peripheralID: String {
        get {
            suite?.string(forKey: "peripheralID")
                ?? UserDefaults.standard.string(forKey: "peripheralID")
                ?? ""
        }
        set {
            suite?.set(newValue, forKey: "peripheralID")
            UserDefaults.standard.set(newValue, forKey: "peripheralID")
        }
    }

    static func forget() {
        token = nil
        macName = ""
        peripheralID = ""
    }

    private static func readToken() -> Data? {
        if let data = suite?.data(forKey: "token"), data.count == LockMiniIDs.tokenLength {
            return data
        }
        if let data = UserDefaults.standard.data(forKey: "token"), data.count == LockMiniIDs.tokenLength {
            return data
        }
        return nil
    }

    private static func writeToken(_ value: Data?) {
        let stored: Data? = (value?.count == LockMiniIDs.tokenLength) ? value : nil
        suite?.set(stored, forKey: "token")
        UserDefaults.standard.set(stored, forKey: "token")
    }
}
