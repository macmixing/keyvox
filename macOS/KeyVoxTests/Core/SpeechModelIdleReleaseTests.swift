import XCTest
@testable import KeyVox

@MainActor
final class SpeechModelIdleReleaseTests: XCTestCase {
    func testReleasesAfterIdleDelay() async {
        let harness = SpeechModelIdleReleaseHarness()
        harness.idleRelease.restartCountdown()
        await harness.waitForDelays(1)
        XCTAssertEqual(harness.releaseCount, 0)

        harness.endDelay(0)
        await harness.idleRelease.countdown?.value

        XCTAssertEqual(harness.releaseCount, 1)
        XCTAssertEqual(harness.delayCount, 1)
    }

    func testBusyAppKeepsModelsForAnotherDelay() async {
        let harness = SpeechModelIdleReleaseHarness()
        harness.isBusy = true
        harness.idleRelease.restartCountdown()
        await harness.waitForDelays(1)

        harness.endDelay(0)
        await harness.waitForDelays(2)
        XCTAssertEqual(harness.releaseCount, 0)

        harness.isBusy = false
        harness.endDelay(1)
        await harness.idleRelease.countdown?.value

        XCTAssertEqual(harness.releaseCount, 1)
    }

    func testActivityAsADelayEndsKeepsModels() async {
        let harness = SpeechModelIdleReleaseHarness()
        harness.idleRelease.restartCountdown()
        await harness.waitForDelays(1)
        let interruptedCountdown = harness.idleRelease.countdown

        harness.endDelay(0)
        harness.idleRelease.restartCountdown()
        await interruptedCountdown?.value
        XCTAssertEqual(harness.releaseCount, 0)

        await harness.waitForDelays(2)
        harness.endDelay(1)
        await harness.idleRelease.countdown?.value

        XCTAssertEqual(harness.releaseCount, 1)
    }

    func testActivityAfterAReleaseStartsANewDelay() async {
        let harness = SpeechModelIdleReleaseHarness()
        for index in 0..<2 {
            harness.idleRelease.restartCountdown()
            await harness.waitForDelays(index + 1)
            harness.endDelay(index)
            await harness.idleRelease.countdown?.value
        }

        XCTAssertEqual(harness.releaseCount, 2)
    }
}

/// Stands in for the idle delay, so each delay ends only when a test ends it.
@MainActor
private final class SpeechModelIdleReleaseHarness {
    var isBusy = false
    private(set) var releaseCount = 0
    private var delays: [CheckedContinuation<Void, Never>] = []
    private var delayWaiter: (count: Int, continuation: CheckedContinuation<Void, Never>)?

    private(set) lazy var idleRelease = SpeechModelIdleRelease(
        isBusy: { [unowned self] in isBusy },
        release: { [unowned self] in releaseCount += 1 },
        waitForIdleDelay: { [unowned self] in await beginDelay() }
    )

    var delayCount: Int { delays.count }

    func waitForDelays(_ count: Int) async {
        guard delays.count < count else { return }
        await withCheckedContinuation { delayWaiter = (count, $0) }
    }

    func endDelay(_ index: Int) {
        delays[index].resume()
    }

    private func beginDelay() async {
        await withCheckedContinuation { continuation in
            delays.append(continuation)
            guard let delayWaiter, delays.count >= delayWaiter.count else { return }
            self.delayWaiter = nil
            delayWaiter.continuation.resume()
        }
    }
}
