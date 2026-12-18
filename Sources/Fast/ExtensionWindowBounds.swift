import AppKit
import YabCoreClient

// chrome.windows.update({left, top, width, height}) on a browser window Yab
// shows (CEF patch 0138). Chromium resizes the concealed window that holds
// the window's pages, which nobody sees; this moves or resizes the window the
// person sees, as a Chromium browser does. Responsive-design extensions and
// browser agents resize the window this way.
//
// Chrome counts in screen points from the top left of the primary display,
// AppKit from its bottom left. A side the extension left out keeps its value,
// so a new width and height alone keep the window's top left corner where it
// is, as in Chrome.
enum ExtensionWindowBounds {
    struct Request: Equatable {
        var left: Int?
        var top: Int?
        var width: Int?
        var height: Int?
    }

    /// The request in a `tab.extensionBounds` event, or nil when it names no
    /// side. A width or height under 1 is dropped, as Chrome refuses one.
    nonisolated static func request(_ params: [String: JSONValue]) -> Request? {
        func side(_ name: String) -> Int? {
            guard let value = params[name]?.number, value.isFinite,
                  abs(value) <= 100_000 else { return nil }
            return Int(value)
        }
        var request = Request(left: side("left"), top: side("top"), width: side("width"), height: side("height"))
        if let width = request.width, width < 1 { request.width = nil }
        if let height = request.height, height < 1 { request.height = nil }
        if request == Request() { return nil }
        return request
    }

    /// The window's new frame in AppKit's coordinates. `primaryHeight`: the
    /// height of the primary display, whose top left is Chrome's origin;
    /// `minSize`: the smallest the window can be.
    nonisolated static func frame(_ request: Request, current: NSRect, primaryHeight: CGFloat,
                                  minSize: NSSize = .zero) -> NSRect {
        let left = request.left.map { CGFloat($0) } ?? current.minX
        let top = request.top.map { CGFloat($0) } ?? (primaryHeight - current.maxY)
        let width = max(request.width.map { CGFloat($0) } ?? current.width, minSize.width)
        let height = max(request.height.map { CGFloat($0) } ?? current.height, minSize.height)
        return NSRect(x: left, y: primaryHeight - top - height, width: width, height: height)
    }

    /// Windows leaving full screen for new bounds, and the last bounds asked
    /// for each: a second request during the transition replaces the first.
    @MainActor private static var leaving: [ObjectIdentifier: (watch: NSObjectProtocol, request: Request)] = [:]

    /// Moves or resizes `window`. A window in full screen leaves it first, as
    /// Chrome's does for new bounds, and takes them once it has left.
    @MainActor static func apply(_ request: Request, to window: NSWindow) {
        let id = ObjectIdentifier(window)
        if leaving[id] != nil {
            leaving[id]?.request = request
            return
        }
        guard window.styleMask.contains(.fullScreen) else {
            place(request, window)
            return
        }
        let watch = NotificationCenter.default.addObserver(
            forName: NSWindow.didExitFullScreenNotification, object: window, queue: .main
        ) { [weak window] _ in
            MainActor.assumeIsolated {
                guard let left = leaving.removeValue(forKey: id) else { return }
                NotificationCenter.default.removeObserver(left.watch)
                if let window { place(left.request, window) }
            }
        }
        leaving[id] = (watch, request)
        window.toggleFullScreen(nil)
    }

    @MainActor private static func place(_ request: Request, _ window: NSWindow) {
        guard let primary = NSScreen.screens.first else { return }
        let frame = Self.frame(request, current: window.frame, primaryHeight: primary.frame.height,
                               minSize: window.minSize)
        window.setFrame(frame, display: true, animate: false)
    }
}
