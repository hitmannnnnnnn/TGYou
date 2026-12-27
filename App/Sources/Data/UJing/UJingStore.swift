import Foundation

/// U净 登录态与常用信息。
///
/// 单独存一份，与教务、学习通的凭据互不干扰：U净 是消费类账号，
/// 与学号体系无关，混在一起会在退出登录时误清。
struct UJingAccount: Codable, Equatable {
    static func positiveID(_ value: Any?) -> Int? {
        if let n = value as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() { return nil }
        let text = (value as? String) ?? (value as? NSNumber)?.stringValue
        guard let text, let id = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)), id > 0 else { return nil }
        return id
    }

    static func retrySchool(_ result: UJingAPI.UJingResult, subject: Int) -> Bool {
        guard subject != UJingAPI.defaultSubjectID else { return false }
        if result.ok { return UJingModels.showerRows(result)?.isEmpty == true }
        return result.message.contains("E:001") && result.message.contains("请求参数验证失败")
    }

    enum WalletIdentity: String {
        case match = "一致", mismatch = "不一致", unknown = "无法核对"
    }

    static func walletIdentity(_ result: UJingAPI.UJingResult?, mobile: String) -> WalletIdentity {
        guard let result, result.ok, let owner = result.object?["userMobile"] as? String,
              [owner, mobile].allSatisfy({ value in
                  value.utf8.count == 11 && value.utf8.allSatisfy { (48...57).contains($0) }
              }) else { return .unknown }
        return owner == mobile ? .match : .mismatch
    }

    func profileSummary(_ profile: UJingAPI.UJingResult?) -> String {
        guard let profile, profile.ok, let data = profile.object else { return "资料不可用" }
        let id = Self.positiveID(data["userId"])
        let owner = id == nil || userID <= 0 ? "未知" : (id == Int(userID) ? "一致" : "不一致")
        let subject = Self.positiveID(data["serviceSubjectId"])
        let school = subject == nil ? "未知" : (subject == UJingAPI.defaultSubjectID ? "学校" : "其他")
        return "资料账号" + owner + "｜资料主体" + school
    }

    static func schoolBalance(_ result: UJingAPI.UJingResult) -> UJingModels.Balance? {
        guard UJingRecharge.Ticket(result) != nil, let balance = UJingModels.balance(result),
              balance.totalFen > 0 || balance.channelFen == 0 else { return nil }
        return balance
    }

    var token: String = ""
    var mobile: String = ""
    var nick: String = ""
    var userID: Int64 = 0
    var serviceSubjectID: Int = UJingAPI.defaultSubjectID
    var college: String = ""
    var loginAt: Int64 = 0
    /// 余额（分）。-1 表示未知/未拉取
    var balanceFen: Int64 = -1
    var balanceAt: Int64 = 0

    var loggedIn: Bool { !token.isEmpty }

    /// 可显示的昵称。
    ///
    /// 平台在用户没设昵称时，`nickName` 返回的就是**手机号本身**
    /// （实测 00000000007）——那是占位，不是昵称，所以这里视为空：
    /// 界面不再把手机号当昵称显示一遍。
    var nickText: String {
        let text = nick.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "" }
        if text == mobile { return "" }
        if text.allSatisfy({ $0.isNumber }) { return "" }
        return text
    }

    /// 余额文本，未知时显示「—」
    var balanceText: String {
        guard balanceFen >= 0 else { return "—" }
        return String(format: "%.2f 元", Double(balanceFen) / 100.0)
    }

    enum CodingKeys: String, CodingKey {
        case token, mobile, nick
        case userID = "userId"
        case serviceSubjectID = "serviceSubjectId"
        case college, loginAt, balanceFen, balanceAt
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        token = try container.decodeIfPresent(String.self, forKey: .token) ?? ""
        mobile = try container.decodeIfPresent(String.self, forKey: .mobile) ?? ""
        nick = try container.decodeIfPresent(String.self, forKey: .nick) ?? ""
        userID = try container.decodeIfPresent(Int64.self, forKey: .userID) ?? 0
        serviceSubjectID = try container.decodeIfPresent(Int.self, forKey: .serviceSubjectID)
            ?? UJingAPI.defaultSubjectID
        college = try container.decodeIfPresent(String.self, forKey: .college) ?? ""
        loginAt = try container.decodeIfPresent(Int64.self, forKey: .loginAt) ?? 0
        balanceFen = try container.decodeIfPresent(Int64.self, forKey: .balanceFen) ?? -1
        balanceAt = try container.decodeIfPresent(Int64.self, forKey: .balanceAt) ?? 0
    }
}

/// U净 的本地存储。
final class UJingStore {
    private let accountFile: URL
    private let lock = NSLock()

    init(directory: URL = AppPaths.container) {
        accountFile = directory.appendingPathComponent("ujing_account.json")
    }

    // MARK: - 登录态

    func account() -> UJingAccount {
        lock.lock()
        defer { lock.unlock() }
        return JsonFileStore.read(UJingAccount.self, from: accountFile) ?? UJingAccount()
    }

    func updateAccount(_ transform: (inout UJingAccount) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        var account = JsonFileStore.read(UJingAccount.self, from: accountFile) ?? UJingAccount()
        transform(&account)
        JsonFileStore.write(account, to: accountFile)
    }

    /// 退出登录：清 token 与余额，**保留手机号**方便下次登录
    func logout() {
        WasherReminder.cancel()
        updateAccount { account in
            account.token = ""
            account.balanceFen = -1
            account.balanceAt = 0
            account.loginAt = 0
        }
    }

}
