import AppKit
import Testing

@testable import Crier

// LaunchTests covers telling a launch at login from one the reader starts.
struct LaunchTests {
    // open builds the open application event, marked with how Crier was launched when kind is set.
    private func open(_ kind: AEKeyword? = nil) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication), targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        if let kind {
            event.setParam(NSAppleEventDescriptor(enumCode: kind), forKeyword: AEKeyword(keyAEPropData))
        }
        return event
    }

    // loginIsBackground opens no window for a launch at login or as a service item.
    @Test func loginIsBackground() {
        #expect(Launch.background(open(keyAELaunchedAsLogInItem)))
        #expect(Launch.background(open(keyAELaunchedAsServiceItem)))
    }

    // readerLaunchesOpenTheWindow opens the window for a plain launch, an unmarked event, or no event at all.
    @Test func readerLaunchesOpenTheWindow() {
        #expect(!Launch.background(open()))
        #expect(!Launch.background(nil))
        let reopen = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEReopenApplication), targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        reopen.setParam(
            NSAppleEventDescriptor(enumCode: keyAELaunchedAsLogInItem), forKeyword: AEKeyword(keyAEPropData))
        #expect(!Launch.background(reopen))
    }
}
