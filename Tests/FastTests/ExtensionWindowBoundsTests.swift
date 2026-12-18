import AppKit
import Testing
import YabCoreClient
@testable import Fast

/// chrome.windows.update({left, top, width, height}) reaches Yab as
/// `tab.extensionBounds` (CEF patch 0138) and moves or resizes the browser
/// window the person sees. Chrome counts from the top left of the primary
/// display, AppKit from its bottom left.
struct ExtensionWindowBoundsTests {
    private typealias Request = ExtensionWindowBounds.Request

    // A 1728 by 1117 primary display, the window at Chrome's (100, 50),
    // 1712 by 1032.
    private let primaryHeight: CGFloat = 1117
    private let current = NSRect(x: 100, y: 1117 - 50 - 1032, width: 1712, height: 1032)

    @Test func readsTheSidesTheExtensionGave() {
        let request = ExtensionWindowBounds.request(["width": .number(1440), "height": .number(900), "tab": .string("t1")])
        #expect(request == Request(left: nil, top: nil, width: 1440, height: 900))
    }

    @Test func refusesARequestWithNoSide() {
        #expect(ExtensionWindowBounds.request(["tab": .string("t1")]) == nil)
        #expect(ExtensionWindowBounds.request(["width": .string("1440")]) == nil)
    }

    @Test func dropsSizesUnderOneAndNumbersOutOfRange() {
        #expect(ExtensionWindowBounds.request(["width": .number(0), "height": .number(-5)]) == nil)
        #expect(ExtensionWindowBounds.request(["left": .number(1e9)]) == nil)
        #expect(ExtensionWindowBounds.request(["left": .number(-200), "width": .number(0)])
                == Request(left: -200, top: nil, width: nil, height: nil))
    }

    @Test func aNewSizeKeepsTheTopLeftCorner() {
        let frame = ExtensionWindowBounds.frame(Request(width: 1440, height: 900), current: current,
                                                primaryHeight: primaryHeight)
        #expect(frame.size == NSSize(width: 1440, height: 900))
        #expect(frame.minX == current.minX)
        #expect(frame.maxY == current.maxY)
    }

    @Test func leftAndTopAreFromThePrimaryDisplaysTopLeft() {
        let frame = ExtensionWindowBounds.frame(Request(left: 0, top: 0, width: 800, height: 600), current: current,
                                                primaryHeight: primaryHeight)
        #expect(frame == NSRect(x: 0, y: 1117 - 600, width: 800, height: 600))
    }

    @Test func aMoveAloneKeepsTheSize() {
        let frame = ExtensionWindowBounds.frame(Request(left: 20, top: 40), current: current,
                                                primaryHeight: primaryHeight)
        #expect(frame == NSRect(x: 20, y: 1117 - 40 - 1032, width: 1712, height: 1032))
    }

    @Test func neverSmallerThanTheWindowsMinimum() {
        let frame = ExtensionWindowBounds.frame(Request(width: 200, height: 100), current: current,
                                                primaryHeight: primaryHeight, minSize: NSSize(width: 500, height: 400))
        #expect(frame.size == NSSize(width: 500, height: 400))
        #expect(frame.maxY == current.maxY)
    }

    /// The helper's event, as YabCore sends it, reaches the same frame a
    /// Chromium browser would give.
    @Test func theHelpersEventMakesChromesFrame() throws {
        let request = try #require(ExtensionWindowBounds.request(
            ["left": .number(10), "top": .number(25), "width": .number(1440), "height": .number(900)]))
        let frame = ExtensionWindowBounds.frame(request, current: current, primaryHeight: primaryHeight)
        #expect(frame.minX == 10)
        #expect(primaryHeight - frame.maxY == 25)
        #expect(frame.size == NSSize(width: 1440, height: 900))
    }
}
