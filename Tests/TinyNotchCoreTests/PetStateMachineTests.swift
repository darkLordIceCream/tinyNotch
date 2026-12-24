import Testing
@testable import TinyNotchCore

@Suite("PetStateMachine")
struct PetStateMachineTests {
    private let config = PetBehaviorConfig(
        petDuration: 1.5,
        gazeRadius: 200,
        gazeHoldDuration: 1.2,
        sleepTimeout: 10.0,
        blinkInterval: 4.0,
        blinkDuration: 0.2,
        microActionInterval: 20.0,
        microActionDuration: 1.5
    )

    @Test("Auto-sleeps after calm period without activity")
    func autoSleepsAfterTimeout() {
        var sm = PetStateMachine(config: config, now: 0)
        #expect(sm.state == .idle)

        sm.tick(now: 9.9)
        #expect(sm.state != .sleeping)

        sm.tick(now: 10.1)
        #expect(sm.state == .sleeping)
    }

    @Test("Nearby mouse move does NOT wake sleeping cat, petting does")
    func onlyPettingWakesSleepingCat() {
        var sm = PetStateMachine(config: config, now: 0)
        sm.tick(now: 11.0)
        #expect(sm.state == .sleeping)

        sm.mouseMovedNearby(dx: 50, dy: 80, now: 12.0)
        #expect(sm.state == .sleeping)

        sm.mouseEnteredPet(now: 13.0)
        #expect(sm.state == .petted)
    }

    @Test("Nearby mouse glance tracks all 6 directions accurately")
    func gazeDirections() {
        #expect(PetStateMachine.gazeDirection(dx: 0, dy: 5) == .center)
        #expect(PetStateMachine.gazeDirection(dx: -100, dy: 0) == .left)
        #expect(PetStateMachine.gazeDirection(dx: 100, dy: 0) == .right)
        #expect(PetStateMachine.gazeDirection(dx: 0, dy: 120) == .down)
        #expect(PetStateMachine.gazeDirection(dx: -100, dy: 100) == .downLeft)
        #expect(PetStateMachine.gazeDirection(dx: 100, dy: 100) == .downRight)
    }

    @Test("Mouse outside gaze radius is ignored")
    func distantMouseIgnored() {
        var sm = PetStateMachine(config: config, now: 0)
        sm.mouseMovedNearby(dx: 250, dy: 0, now: 1.0)
        #expect(sm.state == .idle)
    }

    @Test("Cursor moving on monitor stacked above notch is ignored")
    func upperDisplayMouseIgnored() {
        var sm = PetStateMachine(config: config, now: 0)
        sm.mouseMovedNearby(dx: -40, dy: -80, now: 1.0)
        #expect(sm.state == .idle)
        sm.tick(now: 10.1)
        #expect(sm.state == .sleeping)
    }

    @Test("Petting stays active while hovering and expires calmly after leaving")
    func pettingLifecycle() {
        var sm = PetStateMachine(config: config, now: 0)
        sm.mouseEnteredPet(now: 1.0)
        #expect(sm.state == .petted)

        // While hovering, stays petted past initial duration.
        sm.tick(now: 5.0)
        #expect(sm.state == .petted)

        sm.mouseExitedPet(now: 5.0)
        sm.tick(now: 5.2)
        #expect(sm.state == .petted)

        sm.tick(now: 5.7)
        #expect(sm.state == .idle)
    }

    @Test("Periodic blink starts and returns to idle")
    func blinkCycle() {
        var sm = PetStateMachine(config: config, now: 0)
        sm.tick(now: 4.0)
        #expect(sm.state == .blink)

        sm.tick(now: 4.25)
        #expect(sm.state == .idle)
    }

    @Test("System sleep puts cat to sleep and wake restores idle")
    func systemSleepAndWake() {
        var sm = PetStateMachine(config: config, now: 0)
        sm.mouseEnteredPet(now: 1.0)
        sm.systemWillSleep(now: 2.0)
        #expect(sm.state == .sleeping)
        #expect(!sm.isHoveringPet)

        sm.systemDidWake(now: 100.0)
        #expect(sm.state == .idle)
        sm.tick(now: 105.0)
        #expect(sm.state != .sleeping)
    }

    @Test("Autonomous micro-actions cycle yawn -> stretch -> peek and return to idle")
    func microActionsCycle() {
        let microConfig = PetBehaviorConfig(
            petDuration: 1.5,
            gazeRadius: 200,
            gazeHoldDuration: 1.2,
            sleepTimeout: 40.0,
            blinkInterval: 15.0,
            blinkDuration: 0.2,
            microActionInterval: 3.0,
            microActionDuration: 1.0
        )
        var sm = PetStateMachine(config: microConfig, now: 0)

        sm.tick(now: 3.0)
        #expect(sm.state == .yawn)
        sm.tick(now: 4.1)
        #expect(sm.state == .idle)

        sm.tick(now: 7.2)
        #expect(sm.state == .stretch)
        sm.tick(now: 8.3)
        #expect(sm.state == .idle)

        sm.tick(now: 11.4)
        #expect(sm.state == .peek)
        sm.tick(now: 12.5)
        #expect(sm.state == .idle)
    }

    @Test("Petting and glancing interrupt active micro-actions, and sleep timeout overrides them")
    func microActionInterruptionsAndSleep() {
        let microConfig = PetBehaviorConfig(
            petDuration: 1.5,
            gazeRadius: 200,
            gazeHoldDuration: 1.2,
            sleepTimeout: 6.0,
            blinkInterval: 15.0,
            blinkDuration: 0.2,
            microActionInterval: 4.0,
            microActionDuration: 2.5
        )
        var sm = PetStateMachine(config: microConfig, now: 0)
        sm.tick(now: 4.0)
        #expect(sm.state == .yawn)

        // Sleep timeout triggers even while yawn is still active.
        sm.tick(now: 6.1)
        #expect(sm.state == .sleeping)

        // Wake via petting resets micro-action timer; glancing interrupts stretch cleanly.
        sm.mouseEnteredPet(now: 10.0)
        #expect(sm.state == .petted)
        sm.mouseExitedPet(now: 10.0)
        sm.tick(now: 11.0)
        #expect(sm.state == .idle)

        sm.tick(now: 15.0)
        #expect(sm.state == .stretch)
        sm.mouseMovedNearby(dx: 80, dy: 0, now: 15.2)
        #expect(sm.state == .glancing(.right))
    }
}
