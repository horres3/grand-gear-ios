import Foundation

enum Cloud {
    static let writeGapMs: Int64 = 60_000
}

enum CloudAccountKind: Equatable {
    case none
    case anonymous
    case gameCenter
}

struct CloudAccount: Equatable {
    static let none = CloudAccount(kind: .none)

    let kind: CloudAccountKind
    var name = ""
    var code = ""
}

enum DeletionCode {
    static let length = 8

    static func of(_ uid: String) -> String {
        let c = String(uid.prefix(length)).uppercased()
        guard c.count == length else { return "" }
        return String(c.prefix(length / 2)) + "-" + String(c.suffix(length / 2))
    }

    static func matches(_ entered: String, uid: String) -> Bool {
        let e = plain(String(entered.filter { $0.isLetter || $0.isNumber }))
        return e.count == length && uid.count >= length && plain(String(uid.prefix(length))) == e
    }

    private static func plain(_ code: String) -> String {
        String(code.uppercased().map { c -> Character in
            switch c {
            case "O": return "0"
            case "I", "L": return "1"
            default: return c
            }
        })
    }
}

struct CloudDoc: Equatable {
    let save: String
    let rev: Int64
    let updatedAtMs: Int64
}

enum CloudReply<T> {
    case ok(T)
    case stale(CloudDoc?)
    case failed(offline: Bool, accountGone: Bool = false)
}

protocol CloudSave {
    var available: Bool { get }
    func start(_ done: @escaping (CloudAccount) -> Void)
    func signIn(_ done: @escaping (CloudAccount) -> Void)
    func read(_ done: @escaping (CloudReply<CloudDoc?>) -> Void)
    func write(_ save: String, expectedRev: Int64, _ done: @escaping (CloudReply<CloudDoc>) -> Void)
    func delete(_ done: @escaping (CloudReply<Void>) -> Void)
}

struct NoCloudSave: CloudSave {
    let available = false
    func start(_ done: @escaping (CloudAccount) -> Void) { done(.none) }
    func signIn(_ done: @escaping (CloudAccount) -> Void) { done(.none) }
    func read(_ done: @escaping (CloudReply<CloudDoc?>) -> Void) { done(.failed(offline: false)) }
    func write(_ save: String, expectedRev: Int64, _ done: @escaping (CloudReply<CloudDoc>) -> Void) { done(.failed(offline: false)) }
    func delete(_ done: @escaping (CloudReply<Void>) -> Void) { done(.failed(offline: false)) }
}

enum CloudStatus: Equatable {
    case unavailable, signedOut, syncing, saved, waiting, failed, conflict, corrupt, deleted
}

struct CloudSummary: Equatable {
    let credits: Int
    let cars: Int
    let wins: Int
    var atMs: Int64 = 0
}

struct CloudChoice: Equatable {
    let local: CloudSummary
    let cloud: CloudSummary
    let doc: CloudDoc
}

struct CloudMemo: Equatable {
    var rev: Int64 = 0
    var hash: Int64 = 0
    var off = false
    var savedAtMs: Int64 = 0
}

protocol CloudHost: AnyObject {
    func localSave() -> String
    func localFresh() -> Bool
    func summary(_ save: String) -> CloudSummary?
    func canApply() -> Bool
    func apply(_ save: String) -> Bool
    func nowMs() -> Int64
    func stored(_ memo: CloudMemo)
    func restored()
    func failed(_ message: String)
}

enum CloudStep: Equatable {
    case upload
    case synced(CloudDoc)
    case adopt(CloudDoc, notice: Bool)
    case ask(CloudDoc)
    case corrupt
    case idle
}

enum CloudRules {
    static func javaHash(_ text: String) -> Int32 {
        var h: Int32 = 0
        for unit in text.utf16 { h = 31 &* h &+ Int32(unit) }
        return h
    }

    static func hash(_ text: String) -> Int64 {
        (Int64(text.utf16.count) << 32) | (Int64(javaHash(text)) & 0xFFFF_FFFF)
    }

    static func onRead(_ doc: CloudDoc?, local: String, fresh: Bool, memo: CloudMemo, valid: Bool) -> CloudStep {
        guard let doc else { return memo.off ? .idle : .upload }
        if !valid { return .corrupt }
        if doc.save == local { return .synced(doc) }
        let dirty = hash(local) != memo.hash
        if doc.rev == memo.rev { return dirty ? .upload : .synced(doc) }
        if fresh { return .adopt(doc, notice: true) }
        if !dirty && memo.rev > 0 { return .adopt(doc, notice: false) }
        return .ask(doc)
    }
}

final class CloudSync {
    private let backend: CloudSave
    private let host: CloudHost
    private let post: (@escaping () -> Void) -> Void
    private(set) var memo: CloudMemo
    private(set) var account = CloudAccount.none
    private(set) var status: CloudStatus
    private(set) var choice: CloudChoice?
    private(set) var answered: Bool
    private var lastChoice: CloudChoice?
    private var deferred: CloudDoc?
    private var corruptRev: Int64 = 0
    private var busy = false
    private var readAfter = false
    private var wanted = false
    private var rejoined = false
    private var lastWriteMs = Int64.min / 2

    init(_ backend: CloudSave, host: CloudHost, memo: CloudMemo, post: @escaping (@escaping () -> Void) -> Void) {
        self.backend = backend
        self.host = host
        self.memo = memo
        self.post = post
        status = !backend.available ? .unavailable : memo.off ? .deleted : .signedOut
        answered = !backend.available || memo.off
    }

    var signedIn: Bool { account.kind != .none }

    func start() {
        guard backend.available else { return }
        backend.start { a in self.post { self.signedInAs(a) } }
    }

    func signIn() {
        guard backend.available else { return }
        backend.signIn { a in self.post { self.signedInAs(a) } }
    }

    func request(force: Bool) {
        wanted = true
        flush(force)
    }

    func tick() {
        if wanted { flush(false) }
    }

    func ready() {
        guard let doc = deferred else { return }
        deferred = nil
        decide(doc)
    }

    func saveNow() {
        guard signedIn, !busy else { return }
        if memo.off {
            var next = memo
            next.off = false
            store(next)
        }
        switch status {
        case .conflict: choice = lastChoice
        case .corrupt: upload(host.localSave(), expectedRev: corruptRev)
        default: read()
        }
    }

    func choose(keepCloud: Bool?) {
        guard let c = choice else { return }
        choice = nil
        switch keepCloud {
        case nil: break
        case true?: adopt(c.doc, notice: false)
        case false?: upload(host.localSave(), expectedRev: c.doc.rev)
        }
    }

    func deleteCloud() {
        guard signedIn, !busy else { return }
        busy = true
        status = .syncing
        backend.delete { r in
            self.post {
                self.busy = false
                if case let .failed(offline, gone) = r, !gone {
                    self.status = offline ? .waiting : .failed
                    return
                }
                if case .failed = r { self.account = .none }
                self.choice = nil
                self.lastChoice = nil
                self.deferred = nil
                self.wanted = false
                self.store(CloudMemo(off: true))
                self.status = .deleted
            }
        }
    }

    private func signedInAs(_ a: CloudAccount) {
        account = a
        if a.kind == .none {
            status = .signedOut
            answered = true
        } else if memo.off {
            status = .deleted
            answered = true
        } else {
            read()
        }
    }

    private func read() {
        if busy {
            readAfter = true
            return
        }
        busy = true
        status = .syncing
        backend.read { r in
            self.post {
                self.busy = false
                switch r {
                case let .ok(doc):
                    self.rejoined = false
                    self.decide(doc)
                case let .stale(doc): self.decide(doc)
                case let .failed(offline, gone): self.failed(offline: offline, accountGone: gone)
                }
                self.readQueued()
            }
        }
    }

    private func readQueued() {
        guard readAfter, !busy else { return }
        readAfter = false
        read()
    }

    private func decide(_ doc: CloudDoc?) {
        let local = host.localSave()
        let valid = doc.map { host.summary($0.save) != nil } ?? true
        switch CloudRules.onRead(doc, local: local, fresh: host.localFresh(), memo: memo, valid: valid) {
        case .upload: upload(local, expectedRev: doc?.rev ?? 0)
        case let .synced(d): synced(d, local: local)
        case let .adopt(d, notice): adopt(d, notice: notice)
        case let .ask(d): ask(d, local: local)
        case .corrupt:
            corruptRev = doc?.rev ?? 0
            status = .corrupt
            host.failed("the cloud save is unreadable, rev \(doc.map { String($0.rev) } ?? "null")")
        case .idle: status = .deleted
        }
        if deferred == nil { answered = true }
    }

    private func adopt(_ doc: CloudDoc, notice: Bool) {
        guard host.canApply() else {
            deferred = doc
            status = .syncing
            return
        }
        guard host.apply(doc.save) else {
            corruptRev = doc.rev
            status = .corrupt
            host.failed("the cloud save was refused, rev \(doc.rev)")
            return
        }
        synced(doc, local: host.localSave())
        if notice { host.restored() }
    }

    private func ask(_ doc: CloudDoc, local: String) {
        var mine = host.summary(local) ?? CloudSummary(credits: 0, cars: 0, wins: 0)
        var theirs = host.summary(doc.save) ?? CloudSummary(credits: 0, cars: 0, wins: 0)
        mine.atMs = host.nowMs()
        theirs.atMs = doc.updatedAtMs
        let c = CloudChoice(local: mine, cloud: theirs, doc: doc)
        choice = c
        lastChoice = c
        status = .conflict
    }

    private func upload(_ local: String, expectedRev: Int64) {
        busy = true
        wanted = false
        status = .syncing
        lastWriteMs = host.nowMs()
        backend.write(local, expectedRev: expectedRev) { r in
            self.post {
                self.busy = false
                switch r {
                case let .ok(doc): self.synced(doc, local: local)
                case let .stale(doc): self.decide(doc)
                case let .failed(offline, gone):
                    self.wanted = true
                    self.failed(offline: offline, accountGone: gone)
                }
                self.readQueued()
            }
        }
    }

    private func synced(_ doc: CloudDoc, local: String) {
        lastChoice = nil
        rejoined = false
        store(CloudMemo(rev: doc.rev, hash: CloudRules.hash(local), off: false, savedAtMs: doc.updatedAtMs))
        status = .saved
    }

    private func failed(offline: Bool, accountGone: Bool) {
        if accountGone && !rejoined {
            rejoined = true
            account = .none
            status = .signedOut
            start()
            return
        }
        status = offline ? .waiting : .failed
        answered = true
    }

    private func store(_ m: CloudMemo) {
        memo = m
        host.stored(m)
    }

    private func flush(_ force: Bool) {
        guard !busy, signedIn, !memo.off, choice == nil else { return }
        guard status == .saved || status == .waiting || status == .failed else { return }
        if !force && host.nowMs() - lastWriteMs < Cloud.writeGapMs { return }
        wanted = false
        let local = host.localSave()
        if memo.rev > 0 && CloudRules.hash(local) == memo.hash { return }
        upload(local, expectedRev: memo.rev)
    }
}
