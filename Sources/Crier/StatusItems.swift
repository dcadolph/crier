#if !CRIER_STORE
    import AppKit
    import ApplicationServices

    // StatusItems reads where other apps' status items sit, through Accessibility. Crier's bell only marks the
    // items' left edge until another app adds one, since macOS puts a new item left of the ones already there.
    // A slow app can hold a read up, so reads run off the main thread.
    enum StatusItems {
        // timeout caps how long one app can hold up a read, in seconds.
        static let timeout: Float = 0.1

        // Scan is one read: the apps that hold status items and those items' frames, in window list
        // coordinates, whose origin is the top left of the main display.
        struct Scan: Sendable {
            var owners: [pid_t]
            var frames: [CGRect]
        }

        // read asks each app in pids for its status items.
        nonisolated static func read(_ pids: [pid_t]) -> Scan {
            var scan = Scan(owners: [], frames: [])
            for pid in pids {
                let frames = items(of: pid)
                if !frames.isEmpty {
                    scan.owners.append(pid)
                    scan.frames += frames
                }
            }
            return scan
        }

        // items returns the frames of one app's status items.
        private nonisolated static func items(of pid: pid_t) -> [CGRect] {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, timeout)
            guard let bar = attribute(app, "AXExtrasMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID() else {
                return []
            }
            let children = (attribute(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement]) ?? []
            return children.compactMap { child in
                var point = CGPoint.zero
                var size = CGSize.zero
                guard let position = attribute(child, kAXPositionAttribute),
                    CFGetTypeID(position) == AXValueGetTypeID(),
                    AXValueGetValue(position as! AXValue, .cgPoint, &point),
                    let extent = attribute(child, kAXSizeAttribute), CFGetTypeID(extent) == AXValueGetTypeID(),
                    AXValueGetValue(extent as! AXValue, .cgSize, &size), size.width > 0
                else {
                    return nil
                }
                return CGRect(origin: point, size: size)
            }
        }

        // attribute reads one Accessibility attribute.
        private nonisolated static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else {
                return nil
            }
            return value
        }
    }
#endif
