import Foundation

/// 好友。
///
/// ★ 为什么要存对方密码
///   没有服务器，好友的课表只能靠「用对方的教务账号登录一次」抓回来。
///   密码用 `Crypto` 加密后落盘，和「我的」账号同一套。
struct Friend: Codable, Equatable, Identifiable {
    var id: String
    var nickname: String = ""
    var baseUrl: String = ""
    var account: String = ""
    /// Crypto 加密后的密文；空表示没记密码
    var passwordEnc: String = ""
    var cachedAt: Int64 = 0
    var xnm: Int = 0
    var term: Int = 1
    var student: StudentInfo = StudentInfo()
    var courses: [CourseBlock] = []
    /// 对方学校的作息；空表示还没抓到，渲染时回落到我自己的
    var periodTimes: [PeriodTime] = []

    var hasSchedule: Bool { !courses.isEmpty }


    init(
        id: String, nickname: String = "", baseUrl: String = "",
        account: String = "", passwordEnc: String = "", cachedAt: Int64 = 0,
        xnm: Int = 0, term: Int = 1, student: StudentInfo = StudentInfo(),
        courses: [CourseBlock] = [], periodTimes: [PeriodTime] = []
    ) {
        self.id = id
        self.nickname = nickname
        self.baseUrl = baseUrl
        self.account = account
        self.passwordEnc = passwordEnc
        self.cachedAt = cachedAt
        self.xnm = xnm
        self.term = term
        self.student = student
        self.courses = courses
        self.periodTimes = periodTimes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        nickname = try container.decodeIfPresent(String.self, forKey: .nickname) ?? ""
        baseUrl = try container.decodeIfPresent(String.self, forKey: .baseUrl) ?? ""
        account = try container.decodeIfPresent(String.self, forKey: .account) ?? ""
        passwordEnc = try container.decodeIfPresent(String.self, forKey: .passwordEnc) ?? ""
        cachedAt = try container.decodeIfPresent(Int64.self, forKey: .cachedAt) ?? 0
        xnm = try container.decodeIfPresent(Int.self, forKey: .xnm) ?? 0
        term = try container.decodeIfPresent(Int.self, forKey: .term) ?? 1
        student = try container.decodeIfPresent(StudentInfo.self, forKey: .student) ?? StudentInfo()
        courses = try container.decodeIfPresent([CourseBlock].self, forKey: .courses) ?? []
        periodTimes = try container.decodeIfPresent([PeriodTime].self, forKey: .periodTimes) ?? []
    }
}

/// 好友列表的本地存储。
final class FriendsStore {
    private let file: URL
    private let lock = NSLock()


    init(directory: URL = AppPaths.container) {
        file = directory.appendingPathComponent("friends.json")
    }

    func list() -> [Friend] {
        lock.lock()
        defer { lock.unlock() }
        return JsonFileStore.read([Friend].self, from: file) ?? []
    }

    func save(_ friends: [Friend]) {
        lock.lock()
        defer { lock.unlock() }
        JsonFileStore.write(friends, to: file)
    }

    func upsert(_ friend: Friend) {
        var current = list()
        if let index = current.firstIndex(where: { $0.id == friend.id }) {
            current[index] = friend
        } else {
            current.append(friend)
        }
        save(current)
    }

    func remove(id: String) {
        save(list().filter { $0.id != id })
    }

    func rename(id: String, nickname: String) {
        save(list().map { friend in
            var copy = friend
            if copy.id == id { copy.nickname = nickname }
            return copy
        })
    }
}
