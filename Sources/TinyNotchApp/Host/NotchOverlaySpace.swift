import AppKit
import CoreGraphics
import Darwin
import Foundation

/// Pins the notch panel into its own dedicated SkyLight overlay Space so macOS
/// WindowServer keeps the cat glued to the physical hardware notch during
/// 4-finger trackpad Space swipes and full-screen transitions.
///
/// Symbols are loaded dynamically via `dlopen`/`dlsym`; if unavailable on a
/// future macOS release, `init?()` returns `nil` and the caller falls back cleanly
/// to pure AppKit window levels.
@MainActor
final class NotchOverlaySpace {
    private nonisolated static let skyLightPath = "/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight"
    /// Above all desktop Spaces, Mission Control, and full-screen apps, yet below Lock Screen (300).
    private static let securityAgentSpaceLevel: Int32 = 200
    /// Mask 0x7 removes the window from all user/fullscreen spaces and attaches it exclusively here.
    private static let exclusiveSpaceMask: Int32 = 7

    private typealias MainConnectionIDFn = @convention(c) () -> Int32
    private typealias SpaceCreateFn = @convention(c) (Int32, Int32, CFDictionary?) -> UInt64
    private typealias SpaceDestroyFn = @convention(c) (Int32, UInt64) -> Int32
    private typealias SpaceSetAbsoluteLevelFn = @convention(c) (Int32, UInt64, Int32) -> Int32
    private typealias ShowSpacesFn = @convention(c) (Int32, CFArray) -> Int32
    private typealias HideSpacesFn = @convention(c) (Int32, CFArray) -> Int32
    private typealias AddWindowsAndRemoveFn = @convention(c) (Int32, UInt64, CFArray, Int32) -> Int32
    private typealias RemoveWindowsFromSpacesFn = @convention(c) (Int32, CFArray, CFArray) -> Int32

    private struct Symbols: Sendable {
        let mainConnectionID: MainConnectionIDFn
        let spaceCreate: SpaceCreateFn
        let spaceDestroy: SpaceDestroyFn
        let spaceSetAbsoluteLevel: SpaceSetAbsoluteLevelFn
        let showSpaces: ShowSpacesFn
        let hideSpaces: HideSpacesFn
        let addWindowsAndRemove: AddWindowsAndRemoveFn
        let removeWindowsFromSpaces: RemoveWindowsFromSpacesFn

        static func load() -> Symbols? {
            guard let handle = dlopen(skyLightPath, RTLD_NOW) else {
                return nil
            }
            guard let sMain = dlsym(handle, "SLSMainConnectionID"),
                  let sCreate = dlsym(handle, "SLSSpaceCreate"),
                  let sDestroy = dlsym(handle, "SLSSpaceDestroy"),
                  let sLevel = dlsym(handle, "SLSSpaceSetAbsoluteLevel"),
                  let sShow = dlsym(handle, "SLSShowSpaces"),
                  let sHide = dlsym(handle, "SLSHideSpaces"),
                  let sAdd = dlsym(handle, "SLSSpaceAddWindowsAndRemoveFromSpaces"),
                  let sRemove = dlsym(handle, "SLSRemoveWindowsFromSpaces") else {
                return nil
            }
            return Symbols(
                mainConnectionID: unsafeBitCast(sMain, to: MainConnectionIDFn.self),
                spaceCreate: unsafeBitCast(sCreate, to: SpaceCreateFn.self),
                spaceDestroy: unsafeBitCast(sDestroy, to: SpaceDestroyFn.self),
                spaceSetAbsoluteLevel: unsafeBitCast(sLevel, to: SpaceSetAbsoluteLevelFn.self),
                showSpaces: unsafeBitCast(sShow, to: ShowSpacesFn.self),
                hideSpaces: unsafeBitCast(sHide, to: HideSpacesFn.self),
                addWindowsAndRemove: unsafeBitCast(sAdd, to: AddWindowsAndRemoveFn.self),
                removeWindowsFromSpaces: unsafeBitCast(sRemove, to: RemoveWindowsFromSpacesFn.self)
            )
        }
    }

    private let symbols: Symbols
    private let connection: Int32
    private let spaceID: UInt64
    private var pinnedWindowNumbers: Set<Int> = []
    private var isInvalidated: Bool = false

    static func probeSymbolsAvailable() -> Bool {
        Symbols.load() != nil
    }

    init?() {
        guard let symbols = Symbols.load() else {
            return nil
        }
        let cid = symbols.mainConnectionID()
        let sid = symbols.spaceCreate(cid, 1, nil)
        guard sid != 0 else {
            return nil
        }

        _ = symbols.spaceSetAbsoluteLevel(cid, sid, Self.securityAgentSpaceLevel)
        _ = symbols.showSpaces(cid, [NSNumber(value: sid)] as CFArray)

        self.symbols = symbols
        self.connection = cid
        self.spaceID = sid
    }

    deinit {
        guard !isInvalidated else { return }
        let symbols = self.symbols
        let connection = self.connection
        let spaceID = self.spaceID
        let windows = Array(pinnedWindowNumbers)
        let cleanup: @Sendable () -> Void = {
            Self.teardown(symbols: symbols, connection: connection, spaceID: spaceID, windowNumbers: windows)
        }
        if Thread.isMainThread {
            cleanup()
        } else {
            DispatchQueue.main.async(execute: cleanup)
        }
    }

    func pinWindow(_ window: NSWindow) {
        let windowNumber = window.windowNumber
        guard !isInvalidated, windowNumber > 0 else { return }
        _ = symbols.addWindowsAndRemove(
            connection,
            spaceID,
            [NSNumber(value: windowNumber)] as CFArray,
            Self.exclusiveSpaceMask
        )
        pinnedWindowNumbers.insert(windowNumber)
    }

    func unpinWindow(_ window: NSWindow) {
        let windowNumber = window.windowNumber
        guard !isInvalidated, windowNumber > 0, pinnedWindowNumbers.remove(windowNumber) != nil else {
            return
        }
        let spacesArray = [NSNumber(value: spaceID)] as CFArray
        let windowsArray = [NSNumber(value: windowNumber)] as CFArray
        _ = symbols.removeWindowsFromSpaces(connection, windowsArray, spacesArray)
    }

    func invalidate() {
        guard !isInvalidated else { return }
        isInvalidated = true
        let windows = Array(pinnedWindowNumbers)
        pinnedWindowNumbers.removeAll()
        Self.teardown(symbols: symbols, connection: connection, spaceID: spaceID, windowNumbers: windows)
    }

    private nonisolated static func teardown(
        symbols: Symbols,
        connection: Int32,
        spaceID: UInt64,
        windowNumbers: [Int]
    ) {
        let spacesArray = [NSNumber(value: spaceID)] as CFArray
        if !windowNumbers.isEmpty {
            let windowsArray = windowNumbers.map { NSNumber(value: $0) } as CFArray
            _ = symbols.removeWindowsFromSpaces(connection, windowsArray, spacesArray)
        }
        _ = symbols.hideSpaces(connection, spacesArray)
        _ = symbols.spaceDestroy(connection, spaceID)
    }
}
