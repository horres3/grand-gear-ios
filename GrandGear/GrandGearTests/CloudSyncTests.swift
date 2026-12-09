@testable import GrandGear
import XCTest

private final class FakeCloud: CloudSave {
    let available = true
    var doc: CloudDoc?
    var account = CloudAccount(kind: .gameCenter, name: "Racer")
    var offline = false
    var now: Int64 = 1_000
    var writes = 0
    var reads = 0
    var holdWrites = false
    var held: [() -> Void] = []
    var gone = 0
    var starts = 0
    var accountAfterGone = CloudAccount(kind: .anonymous, code: "NEW0-0001")
    var goneOnDelete = false

    init(_ doc: CloudDoc? = nil) {
        self.doc = doc
    }

    func start(_ done: @escaping (CloudAccount) -> Void) {
        starts += 1
        done(account)
    }

    func signIn(_ done: @escaping (CloudAccount) -> Void) { done(account) }

    func read(_ done: @escaping (CloudReply<CloudDoc?>) -> Void) {
        reads += 1
        if gone > 0 {
            gone -= 1
            account = accountAfterGone
            return done(.failed(offline: false, accountGone: true))
        }
        done(offline ? .failed(offline: true) : .ok(doc))
    }

    func write(_ save: String, expectedRev: Int64, _ done: @escaping (CloudReply<CloudDoc>) -> Void) {
        if holdWrites {
            held.append {
                self.holdWrites = false
                self.write(save, expectedRev: expectedRev, done)
            }
            return
        }
        if offline { return done(.failed(offline: true)) }
        if (doc?.rev ?? 0) != expectedRev { return done(.stale(doc)) }
        writes += 1
        let next = CloudDoc(save: save, rev: expectedRev + 1, updatedAtMs: now)
        doc = next
        done(.ok(next))
    }

    func delete(_ done: @escaping (CloudReply<Void>) -> Void) {
        if goneOnDelete { return done(.failed(offline: false, accountGone: true)) }
        if offline { return done(.failed(offline: true)) }
        doc = nil
        done(.ok(()))
    }

    func otherDeviceWrites(_ save: String) {
        doc = CloudDoc(save: save, rev: (doc?.rev ?? 0) + 1, updatedAtMs: now)
    }
}

private final class FakeHost: CloudHost {
    var local: String
    var fresh = false
    var applyAllowed = true
    var refuse = false
    var now: Int64 = 0
    var memo = CloudMemo()
    var restoredCount = 0
    var failures: [String] = []

    init(_ local: String) {
        self.local = local
    }

    func localSave() -> String { local }
    func localFresh() -> Bool { fresh }

    func summary(_ save: String) -> CloudSummary? {
        let parts = save.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 3 else { return nil }
        let keys = ["credits", "cars", "wins"]
        var values: [Int] = []
        for (i, key) in keys.enumerated() {
            guard parts[i].hasPrefix(key + "="), let v = Int(parts[i].dropFirst(key.count + 1)) else { return nil }
            values.append(v)
        }
        return CloudSummary(credits: values[0], cars: values[1], wins: values[2])
    }

    func canApply() -> Bool { applyAllowed }

    func apply(_ save: String) -> Bool {
        guard !refuse, summary(save) != nil else { return false }
        local = save
        fresh = false
        return true
    }

    func nowMs() -> Int64 { now }
    func stored(_ memo: CloudMemo) { self.memo = memo }
    func restored() { restoredCount += 1 }
    func failed(_ message: String) { failures.append(message) }
}

private let start = "credits=500;cars=1;wins=0"
private let midgame = "credits=12400;cars=3;wins=2"
private let late = "credits=18900;cars=4;wins=3"

final class CloudSyncTests: XCTestCase {
    private func sync(_ cloud: CloudSave, _ host: CloudHost, _ memo: CloudMemo = CloudMemo()) -> CloudSync {
        CloudSync(cloud, host: host, memo: memo) { $0() }
    }

    private func fresh(_ local: String) -> FakeHost {
        let host = FakeHost(local)
        host.fresh = true
        return host
    }

    func testANewPhoneTakesTheCloudProgressWithoutAskingAndSaysSo() {
        let cloud = FakeCloud(CloudDoc(save: late, rev: 7, updatedAtMs: 500))
        let host = fresh(start)
        let s = sync(cloud, host)
        s.start()
        XCTAssertEqual(host.local, late)
        XCTAssertEqual(s.status, .saved)
        XCTAssertEqual(host.memo.rev, 7)
        XCTAssertEqual(host.restoredCount, 1)
        XCTAssertNil(s.choice)
        XCTAssertEqual(cloud.writes, 0)
    }

    func testTheFirstSignInWithAnEmptyCloudUploadsTheLocalProgress() {
        let cloud = FakeCloud()
        let host = FakeHost(midgame)
        let s = sync(cloud, host)
        s.start()
        XCTAssertEqual(cloud.doc?.save, midgame)
        XCTAssertEqual(host.memo.rev, 1)
        XCTAssertEqual(s.status, .saved)
    }

    func testTwoDifferentProgressesAskThePlayerAndLaterChangesNothing() throws {
        let cloud = FakeCloud(CloudDoc(save: late, rev: 4, updatedAtMs: 500))
        let host = FakeHost(midgame)
        let s = sync(cloud, host)
        s.start()
        let choice = try XCTUnwrap(s.choice)
        XCTAssertEqual(choice.local, CloudSummary(credits: 12400, cars: 3, wins: 2, atMs: 0))
        XCTAssertEqual(choice.cloud, CloudSummary(credits: 18900, cars: 4, wins: 3, atMs: 500))
        XCTAssertEqual(s.status, .conflict)
        s.choose(keepCloud: nil)
        s.request(force: true)
        host.now += 10 * Cloud.writeGapMs
        s.tick()
        XCTAssertEqual(host.local, midgame)
        XCTAssertEqual(cloud.doc?.save, late)
        XCTAssertEqual(cloud.writes, 0)
        s.saveNow()
        XCTAssertEqual(s.choice, choice)
    }

    func testKeepingTheCloudProgressReplacesTheLocalOne() {
        let cloud = FakeCloud(CloudDoc(save: late, rev: 4, updatedAtMs: 500))
        let host = FakeHost(midgame)
        let s = sync(cloud, host)
        s.start()
        s.choose(keepCloud: true)
        XCTAssertEqual(host.local, late)
        XCTAssertEqual(host.memo.rev, 4)
        XCTAssertEqual(s.status, .saved)
        XCTAssertEqual(host.restoredCount, 0)
        XCTAssertEqual(cloud.writes, 0)
    }

    func testKeepingTheLocalProgressReplacesTheCloudOne() {
        let cloud = FakeCloud(CloudDoc(save: late, rev: 4, updatedAtMs: 500))
        let host = FakeHost(midgame)
        let s = sync(cloud, host)
        s.start()
        s.choose(keepCloud: false)
        XCTAssertEqual(cloud.doc?.save, midgame)
        XCTAssertEqual(cloud.doc?.rev, 5)
        XCTAssertEqual(host.memo.rev, 5)
        XCTAssertEqual(host.local, midgame)
    }

    func testAWriteOverANewerCloudAsksInsteadOfOverwriting() {
        let cloud = FakeCloud()
        let host = FakeHost(midgame)
        let s = sync(cloud, host)
        s.start()
        cloud.otherDeviceWrites(late)
        host.local = "credits=13000;cars=3;wins=2"
        s.request(force: true)
        XCTAssertEqual(cloud.doc?.save, late)
        XCTAssertNotNil(s.choice)
        XCTAssertEqual(s.status, .conflict)
    }

    func testAnotherPhonesProgressIsTakenSilentlyWhenThisPhoneChangedNothing() {
        let cloud = FakeCloud()
        let host = FakeHost(midgame)
        sync(cloud, host).start()
        cloud.otherDeviceWrites(late)
        let again = sync(cloud, host, host.memo)
        again.start()
        XCTAssertEqual(host.local, late)
        XCTAssertNil(again.choice)
        XCTAssertEqual(host.restoredCount, 0)
    }

    func testWritesWaitAMinuteBetweenThemButAPauseWritesAtOnce() {
        let cloud = FakeCloud()
        let host = FakeHost(midgame)
        let s = sync(cloud, host)
        s.start()
        XCTAssertEqual(cloud.writes, 1)
        host.local = "credits=12500;cars=3;wins=2"
        s.request(force: false)
        XCTAssertEqual(cloud.writes, 1)
        host.now += Cloud.writeGapMs - 1
        s.tick()
        XCTAssertEqual(cloud.writes, 1)
        host.now += 1
        s.tick()
        XCTAssertEqual(cloud.writes, 2)
        host.local = "credits=12600;cars=3;wins=2"
        s.request(force: true)
        XCTAssertEqual(cloud.writes, 3)
        XCTAssertEqual(cloud.doc?.save, "credits=12600;cars=3;wins=2")
    }

    func testAnUnchangedProgressIsNotWrittenAgain() {
        let cloud = FakeCloud()
        let s = sync(cloud, FakeHost(midgame))
        s.start()
        for _ in 0..<5 { s.request(force: true) }
        XCTAssertEqual(cloud.writes, 1)
    }

    func testAnUnreadableCloudCopyIsNeitherAppliedNorOverwrittenUntilThePlayerSaves() {
        let cloud = FakeCloud(CloudDoc(save: "{broken", rev: 3, updatedAtMs: 500))
        let host = FakeHost(midgame)
        let s = sync(cloud, host)
        s.start()
        XCTAssertEqual(s.status, .corrupt)
        XCTAssertEqual(host.local, midgame)
        XCTAssertEqual(host.failures.count, 1)
        XCTAssertFalse(host.failures[0].contains("broken"))
        s.request(force: true)
        XCTAssertEqual(cloud.doc?.save, "{broken")
        s.saveNow()
        XCTAssertEqual(cloud.doc?.save, midgame)
        XCTAssertEqual(s.status, .saved)
    }

    func testACopyTheGameRefusesToApplyLeavesTheLocalProgressAlone() {
        let cloud = FakeCloud(CloudDoc(save: "credits=1;cars=1;wins=0;", rev: 2, updatedAtMs: 500))
        let host = fresh(start)
        host.refuse = true
        let s = sync(cloud, host)
        s.start()
        XCTAssertEqual(s.status, .corrupt)
        XCTAssertEqual(host.localSave(), start)
    }

    func testWithoutANetworkTheWriteWaitsAndGoesOutLater() {
        let cloud = FakeCloud()
        let host = FakeHost(midgame)
        let s = sync(cloud, host)
        s.start()
        cloud.offline = true
        host.local = "credits=12500;cars=3;wins=2"
        s.request(force: true)
        XCTAssertEqual(s.status, .waiting)
        cloud.offline = false
        host.now += Cloud.writeGapMs
        s.tick()
        XCTAssertEqual(cloud.doc?.save, "credits=12500;cars=3;wins=2")
        XCTAssertEqual(s.status, .saved)
    }

    func testASignInWithoutANetworkWaitsAndTheNextSaveFindsTheCloudCopy() {
        let cloud = FakeCloud(CloudDoc(save: late, rev: 2, updatedAtMs: 500))
        cloud.offline = true
        let host = fresh(start)
        let s = sync(cloud, host)
        s.start()
        XCTAssertEqual(s.status, .waiting)
        cloud.offline = false
        s.request(force: true)
        XCTAssertEqual(host.local, late)
        XCTAssertEqual(host.restoredCount, 1)
    }

    func testCloudProgressWaitsForTheMenuWhenItArrivesDuringAnotherScreen() {
        let cloud = FakeCloud(CloudDoc(save: late, rev: 7, updatedAtMs: 500))
        let host = fresh(start)
        host.applyAllowed = false
        let s = sync(cloud, host)
        s.start()
        XCTAssertEqual(host.local, start)
        s.request(force: true)
        XCTAssertEqual(cloud.writes, 0)
        host.applyAllowed = true
        s.ready()
        XCTAssertEqual(host.local, late)
        XCTAssertEqual(host.restoredCount, 1)
    }

    func testProgressMadeWhileTheCloudCopyWaitedIsAskedAboutNotOverwritten() {
        let cloud = FakeCloud()
        let host = FakeHost(midgame)
        sync(cloud, host).start()
        cloud.otherDeviceWrites(late)
        host.applyAllowed = false
        let again = sync(cloud, host, host.memo)
        again.start()
        host.local = "credits=13000;cars=3;wins=2"
        host.applyAllowed = true
        again.ready()
        XCTAssertEqual(host.local, "credits=13000;cars=3;wins=2")
        XCTAssertNotNil(again.choice)
        XCTAssertEqual(again.status, .conflict)
    }

    func testDeletingTheCloudDataKeepsTheLocalProgressAndStopsWritingUntilSaveNow() {
        let cloud = FakeCloud()
        let host = FakeHost(midgame)
        let s = sync(cloud, host)
        s.start()
        s.deleteCloud()
        XCTAssertNil(cloud.doc)
        XCTAssertEqual(host.local, midgame)
        XCTAssertTrue(host.memo.off)
        XCTAssertEqual(s.status, .deleted)
        host.local = "credits=12500;cars=3;wins=2"
        s.request(force: true)
        XCTAssertNil(cloud.doc)
        let restarted = sync(cloud, host, host.memo)
        restarted.start()
        XCTAssertEqual(restarted.status, .deleted)
        XCTAssertNil(cloud.doc)
        restarted.saveNow()
        XCTAssertEqual(cloud.doc?.save, "credits=12500;cars=3;wins=2")
        XCTAssertFalse(host.memo.off)
    }

    func testWithoutACloudTheGameOnlyPlaysLocally() {
        let host = FakeHost(midgame)
        let s = sync(NoCloudSave(), host)
        s.start()
        s.request(force: true)
        s.saveNow()
        XCTAssertEqual(s.status, .unavailable)
        XCTAssertFalse(s.signedIn)
        XCTAssertEqual(host.memo, CloudMemo())
    }

    func testAPlayerWithoutAnAccountStaysLocal() {
        let cloud = FakeCloud()
        cloud.account = .none
        let s = sync(cloud, FakeHost(midgame))
        s.start()
        s.request(force: true)
        XCTAssertEqual(s.status, .signedOut)
        XCTAssertEqual(cloud.reads, 0)
        XCTAssertNil(cloud.doc)
    }

    func testASignInDuringAWriteReadsOnlyAfterTheWriteFinished() {
        let cloud = FakeCloud()
        let s = sync(cloud, FakeHost(midgame))
        cloud.holdWrites = true
        s.start()
        XCTAssertEqual(cloud.reads, 1)
        s.signIn()
        XCTAssertEqual(cloud.reads, 1)
        cloud.held.removeFirst()()
        XCTAssertEqual(cloud.reads, 2)
        XCTAssertEqual(cloud.writes, 1)
        XCTAssertNil(s.choice)
        XCTAssertEqual(s.status, .saved)
    }

    func testTheRulesCoverEveryCase() {
        let memo = CloudMemo(rev: 3, hash: CloudRules.hash(midgame))
        let doc = CloudDoc(save: late, rev: 3, updatedAtMs: 0)
        let next = CloudDoc(save: late, rev: 4, updatedAtMs: 0)
        var off = memo
        off.off = true
        XCTAssertEqual(CloudRules.onRead(nil, local: midgame, fresh: false, memo: memo, valid: true), .upload)
        XCTAssertEqual(CloudRules.onRead(nil, local: midgame, fresh: false, memo: off, valid: true), .idle)
        XCTAssertEqual(CloudRules.onRead(doc, local: midgame, fresh: false, memo: memo, valid: false), .corrupt)
        let same = CloudDoc(save: midgame, rev: 9, updatedAtMs: 0)
        XCTAssertEqual(CloudRules.onRead(same, local: midgame, fresh: false, memo: CloudMemo(), valid: true), .synced(same))
        XCTAssertEqual(CloudRules.onRead(doc, local: midgame, fresh: false, memo: memo, valid: true), .synced(doc))
        XCTAssertEqual(CloudRules.onRead(doc, local: start, fresh: false, memo: memo, valid: true), .upload)
        XCTAssertEqual(CloudRules.onRead(next, local: start, fresh: true, memo: memo, valid: true), .adopt(next, notice: true))
        XCTAssertEqual(CloudRules.onRead(next, local: midgame, fresh: false, memo: memo, valid: true), .adopt(next, notice: false))
        XCTAssertEqual(CloudRules.onRead(next, local: start, fresh: false, memo: memo, valid: true), .ask(next))
        XCTAssertEqual(CloudRules.onRead(doc, local: midgame, fresh: false, memo: CloudMemo(), valid: true), .ask(doc))
    }

    func testTheHashIsJavasSoAMemoWrittenOnAndroidStillMatches() {
        XCTAssertEqual(CloudRules.javaHash(""), 0)
        XCTAssertEqual(CloudRules.javaHash("hello"), 99_162_322)
        XCTAssertEqual(CloudRules.javaHash("Привет"), 1_177_014_952)
        XCTAssertEqual(CloudRules.hash("hello"), (5 << 32) | 99_162_322)
        XCTAssertEqual(CloudRules.hash(midgame) & 0xFFFF_FFFF, Int64(UInt32(bitPattern: CloudRules.javaHash(midgame))))
    }

    func testAnAccountDeletedOnTheServerIsJoinedAgainAndThePhoneProgressGoesUp() {
        let cloud = FakeCloud()
        cloud.gone = 1
        let host = FakeHost(midgame)
        let s = sync(cloud, host, CloudMemo(rev: 6, hash: CloudRules.hash(midgame), off: false, savedAtMs: 500))
        s.start()
        XCTAssertEqual(cloud.starts, 2)
        XCTAssertEqual(s.account.code, "NEW0-0001")
        XCTAssertEqual(s.status, .saved)
        XCTAssertEqual(cloud.doc?.save, midgame)
        XCTAssertEqual(cloud.doc?.rev, 1)
        XCTAssertEqual(host.memo.rev, 1)
    }

    func testAnAccountThatIsGoneAgainRightAfterJoiningIsNotJoinedInALoop() {
        let cloud = FakeCloud()
        cloud.gone = 5
        let s = sync(cloud, FakeHost(midgame))
        s.start()
        XCTAssertEqual(cloud.starts, 2)
        XCTAssertEqual(s.status, .failed)
    }

    func testTheDeletionCodeIsTheFirstEightCharactersOfTheAccountInTwoGroups() {
        XCTAssertEqual(DeletionCode.of("DLCQbB9DYUUsIVu2hJXEGFXA8fR2"), "DLCQ-BB9D")
        XCTAssertEqual(DeletionCode.of("short"), "")
        XCTAssertTrue(DeletionCode.matches("dlcq-bb9d", uid: "DLCQbB9DYUUsIVu2hJXEGFXA8fR2"))
        XCTAssertTrue(DeletionCode.matches(" DLCQ BB9D ", uid: "DLCQbB9DYUUsIVu2hJXEGFXA8fR2"))
        XCTAssertTrue(DeletionCode.matches("RD81-B0Y5", uid: "rd8IbOY54mZx0HpYwRG1NvBHmUT2"))
        XCTAssertTrue(DeletionCode.matches("rd8l-boy5", uid: "rd8IbOY54mZx0HpYwRG1NvBHmUT2"))
        XCTAssertFalse(DeletionCode.matches("DLCQ-BB9", uid: "DLCQbB9DYUUsIVu2hJXEGFXA8fR2"))
        XCTAssertFalse(DeletionCode.matches("DLCQ-BB9E", uid: "DLCQbB9DYUUsIVu2hJXEGFXA8fR2"))
        XCTAssertFalse(DeletionCode.matches("", uid: ""))
    }

    func testDeletingWhenTheAccountIsAlreadyGoneCountsAsDeleted() {
        let cloud = FakeCloud(CloudDoc(save: midgame, rev: 2, updatedAtMs: 500))
        let host = FakeHost(midgame)
        let s = sync(cloud, host)
        s.start()
        cloud.goneOnDelete = true
        s.deleteCloud()
        XCTAssertEqual(s.status, .deleted)
        XCTAssertTrue(host.memo.off)
        XCTAssertEqual(s.account.kind, .none)
        XCTAssertEqual(cloud.starts, 1)
    }

    func testTheCloudHasAnsweredOnceItReadFailedSignedOutOrIsNotThere() {
        XCTAssertTrue(sync(NoCloudSave(), FakeHost(start)).answered)
        let waiting = sync(FakeCloud(), fresh(start))
        XCTAssertFalse(waiting.answered)
        waiting.start()
        XCTAssertTrue(waiting.answered)
        let offlineCloud = FakeCloud()
        offlineCloud.offline = true
        let offline = sync(offlineCloud, fresh(start))
        offline.start()
        XCTAssertTrue(offline.answered)
        let noAccount = FakeCloud()
        noAccount.account = .none
        let signedOut = sync(noAccount, FakeHost(start))
        signedOut.start()
        XCTAssertTrue(signedOut.answered)
    }

    func testARestoreHeldBackByTheScreenIsNotAnAnswerYet() {
        let host = fresh(start)
        host.applyAllowed = false
        let s = sync(FakeCloud(CloudDoc(save: late, rev: 3, updatedAtMs: 500)), host)
        s.start()
        XCTAssertFalse(s.answered)
        host.applyAllowed = true
        s.ready()
        XCTAssertTrue(s.answered)
        XCTAssertEqual(host.local, late)
    }
}
