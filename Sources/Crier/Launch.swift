import AppKit

// Launch tells how Crier was started.
enum Launch {
    // background reports whether the event that started Crier marks a launch at login, which opens no window.
    // Launches from Finder, Spotlight, the Dock, or the open command carry no such mark and open the window.
    static func background(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventClass == AEEventClass(kCoreEventClass),
            event.eventID == AEEventID(kAEOpenApplication)
        else {
            return false
        }
        let kind = event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
        return kind == OSType(keyAELaunchedAsLogInItem) || kind == OSType(keyAELaunchedAsServiceItem)
    }
}
