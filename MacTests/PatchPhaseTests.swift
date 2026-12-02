import IPAPatcherCore
import XCTest

@testable import ArknightsPatcher

final class PatchPhaseTests: XCTestCase {
    private let running = PatchPhase.running(TestFixtures.runningPatch())

    func testIdleOnlyAllowsRunning() {
        XCTAssertTrue(PatchPhase.idle.canTransition(to: running))
        XCTAssertFalse(PatchPhase.idle.canTransition(to: .idle))
        XCTAssertFalse(PatchPhase.idle.canTransition(to: .failed(TestFixtures.failure())))
    }

    func testRunningAllowedTerminals() {
        XCTAssertTrue(running.canTransition(to: .finished(TestFixtures.commit())))
        XCTAssertTrue(running.canTransition(to: .failed(TestFixtures.failure())))
        XCTAssertTrue(running.canTransition(to: .cancelled(fileName: "a.ipa")))
    }

    func testRunningRejectsNonTerminalTargets() {
        XCTAssertFalse(running.canTransition(to: .idle))
        XCTAssertFalse(running.canTransition(to: running))
    }

    func testTerminalOnlyAllowsIdle() {
        let terminals: [PatchPhase] = [
            .finished(TestFixtures.commit()),
            .failed(TestFixtures.failure()),
            .cancelled(fileName: "a.ipa")
        ]
        for terminal in terminals {
            XCTAssertTrue(terminal.isTerminal)
            XCTAssertTrue(terminal.canTransition(to: .idle), "\(terminal) 应允许回到 idle")
            XCTAssertFalse(terminal.canTransition(to: running), "\(terminal) 不得直接回到 running")
            XCTAssertFalse(terminal.canTransition(to: terminal))
        }
    }

    func testTransitionsAreExhaustivelyTyped() {
        // 穷举所有 (from, to) 组合，确保只有迁移表列出的边成立。
        let all: [PatchPhase] = [
            .idle,
            running,
            .finished(TestFixtures.commit()),
            .failed(TestFixtures.failure()),
            .cancelled(fileName: "a.ipa")
        ]
        for from in all {
            for to in all {
                let allowed = from.canTransition(to: to)
                switch (from, to) {
                case (.idle, .running):
                    XCTAssertTrue(allowed)
                case (.running, .finished), (.running, .failed), (.running, .cancelled):
                    XCTAssertTrue(allowed)
                default:
                    if case (.finished, .idle) = (from, to) {
                        XCTAssertTrue(allowed)
                    } else if case (.failed, .idle) = (from, to) {
                        XCTAssertTrue(allowed)
                    } else if case (.cancelled, .idle) = (from, to) {
                        XCTAssertTrue(allowed)
                    } else {
                        XCTAssertFalse(allowed, "\(from) → \(to) 不应被允许")
                    }
                }
            }
        }
    }
}

enum TestFixtures {
    static func hostProfile() -> HostIPAProfile {
        HostIPAProfile(
            sourceFileName: "Arknights.ipa",
            sourceFileSize: 1024,
            appRoot: "Payload/Arknights.app/",
            displayName: "明日方舟",
            bundleID: "com.hypergryph.arknights",
            version: "2.8.01",
            build: "84",
            executableName: "Arknights",
            minimumOSVersion: "13.0",
            entryCount: 1,
            binaries: []
        )
    }

    static func runningPatch() -> RunningPatch {
        RunningPatch(
            fileName: "Arknights.ipa",
            fileSize: 1024,
            host: nil,
            progress: PatchProgress(stage: .verifyingKit, fractionCompleted: 0, detailMessage: "准备中")
        )
    }

    static func failure() -> PatchFailure {
        PatchFailure(
            fileName: "Arknights.ipa",
            host: nil,
            title: "失败",
            message: "原因",
            detail: "detail"
        )
    }

    static func commit() -> PatchCommit {
        let outputURL = URL(fileURLWithPath: "/tmp/out.ipa")
        let result = PatchExecutionResult(
            outputURL: outputURL,
            suggestedExportFilename: "out.ipa",
            hostProfile: hostProfile(),
            revision: "test",
            outputBytes: 1,
            preservedSourceFiles: 0,
            modifiedEntries: [],
            addedEntries: [],
            removedEntries: [],
            zipCRCVerified: true,
            durationSeconds: 1
        )
        return PatchCommit(result: result, savedAt: outputURL)
    }
}
