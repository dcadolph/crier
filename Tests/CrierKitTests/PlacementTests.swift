import CoreGraphics
import Testing

@testable import CrierKit

// PlacementTests covers where the ticker panels go.
struct PlacementTests {
    // bar is a 1512 by 982 display with a 33 point menu bar.
    let bar = Bar(frame: CGRect(x: 0, y: 0, width: 1512, height: 982), height: 33)

    // hiddenBar hides the ticker.
    @Test func hiddenBar() {
        let hidden = Bar(frame: bar.frame, height: 0)
        #expect(one(Placement.frames(bar: hidden, settings: Settings())) == nil)
    }

    // strip spans the display just under the bar.
    @Test func strip() {
        var settings = Settings()
        settings.place = .belowMenuBar
        #expect(one(Placement.frames(bar: bar, settings: settings)) == CGRect(x: 0, y: 925, width: 1512, height: 24))
    }

    // centered sits in the middle of the bar, and an offset shifts it until the screen edge stops it.
    @Test func centeredAndOffset() {
        var settings = Settings()
        settings.fill = false
        settings.width = 500
        #expect(one(Placement.frames(bar: bar, settings: settings)) == CGRect(x: 506, y: 949, width: 500, height: 33))
        settings.offset = 10_000
        #expect(one(Placement.frames(bar: bar, settings: settings))?.maxX == 1500)
        settings.width = 5000
        settings.offset = 0
        #expect(one(Placement.frames(bar: bar, settings: settings))?.width == 1488)
    }

    // notch moves the ticker beside the camera housing.
    @Test func notch() {
        let notched = Bar(frame: bar.frame, height: 33, notch: CGRect(x: 666, y: 949, width: 180, height: 33))
        var settings = Settings()
        settings.fill = false
        settings.width = 400
        #expect(one(Placement.frames(bar: notched, settings: settings))?.minX == 858)
        settings.offset = -10
        #expect(one(Placement.frames(bar: notched, settings: settings))?.maxX == 654)
    }

    // wide is the owner's 5120 point display with a 30 point bar, the main display, so screen y starts at 0.
    let wide = Bar(frame: CGRect(x: 0, y: 0, width: 5120, height: 1440), height: 30)
    // clock is Fuginaut's clock, 160 points wide and centered in the wide bar.
    let clock = CGRect(x: 2480, y: 1410, width: 160, height: 30)
    // room keeps 900 points for menus and 700 for status items.
    var room: Room {
        Room(menus: 900, items: 700)
    }

    // menuBar returns default menu bar settings with the given position, fill, and width.
    private func menuBar(_ position: Position, fill: Bool = false, width: Double = 600) -> CrierKit.Settings {
        var settings = CrierKit.Settings()
        settings.position = position
        settings.fill = fill
        settings.width = width
        return settings
    }

    // fillSpansOpenBar runs from the menus to the status items, each with a margin.
    @Test func fillSpansOpenBar() {
        let frame = one(Placement.frames(bar: wide, settings: menuBar(.center, fill: true), room: room))
        #expect(frame == CGRect(x: 912, y: 1410, width: 3496, height: 30))
    }

    // fillSides stops at the middle of the bar, or at the clock when it is there.
    @Test func fillSides() {
        let left = one(Placement.frames(bar: wide, settings: menuBar(.leftOfCenter, fill: true), room: room))
        #expect(left?.minX == 912)
        #expect(left?.maxX == 2548)
        let right = one(Placement.frames(bar: wide, settings: menuBar(.rightOfCenter, fill: true), room: room))
        #expect(right?.minX == 2572)
        #expect(right?.maxX == 4408)
        var clocked = room
        clocked.obstacles = [clock]
        let leftOfClock = one(Placement.frames(bar: wide, settings: menuBar(.leftOfCenter, fill: true), room: clocked))
        #expect(leftOfClock?.maxX == 2468)
        let rightOfClock = one(
            Placement.frames(bar: wide, settings: menuBar(.rightOfCenter, fill: true), room: clocked))
        #expect(rightOfClock?.minX == 2652)
    }

    // fillCenterSplits runs the ticker on both sides of the clock, left to right.
    @Test func fillCenterSplits() {
        let frames = Placement.frames(
            bar: wide, settings: menuBar(.center, fill: true), room: Room(menus: 900, items: 300, obstacles: [clock]))
        #expect(
            frames == [
                CGRect(x: 912, y: 1410, width: 1556, height: 30), CGRect(x: 2652, y: 1410, width: 2156, height: 30),
            ])
    }

    // fillSkipsNarrowSide leaves out a stretch too narrow to read, such as the sliver beside a clock pushed
    // against the menus.
    @Test func fillSkipsNarrowSide() {
        let nearMenus = CGRect(x: 1000, y: 1410, width: 160, height: 30)
        let frames = Placement.frames(
            bar: wide, settings: menuBar(.center, fill: true),
            room: Room(menus: 900, items: 700, obstacles: [nearMenus]))
        #expect(frames == [CGRect(x: 1172, y: 1410, width: 3236, height: 30)])
    }

    // fillNotchAndClock runs the ticker in all three stretches a notch and a clock leave.
    @Test func fillNotchAndClock() {
        let notched = Bar(frame: wide.frame, height: 30, notch: CGRect(x: 2000, y: 1410, width: 200, height: 30))
        let frames = Placement.frames(
            bar: notched, settings: menuBar(.center, fill: true), room: Room(menus: 300, items: 700, obstacles: [clock])
        )
        #expect(frames.map(\.minX) == [312, 2212, 2652])
        #expect(frames.map(\.maxX) == [1988, 2468, 4408])
    }

    // positions place a fixed width ticker in the middle, ending left of it, or starting right of it.
    @Test func positions() {
        #expect(one(Placement.frames(bar: wide, settings: menuBar(.center), room: room))?.minX == 2260)
        #expect(one(Placement.frames(bar: wide, settings: menuBar(.leftOfCenter), room: room))?.maxX == 2548)
        #expect(one(Placement.frames(bar: wide, settings: menuBar(.rightOfCenter), room: room))?.minX == 2572)
    }

    // clockSteps moves each position clear of Fuginaut's clock: left of center to its left, right of center to
    // its right, and center the shorter way, which is right on a tie.
    @Test func clockSteps() {
        let clocked = Room(menus: 900, items: 700, obstacles: [clock])
        #expect(one(Placement.frames(bar: wide, settings: menuBar(.leftOfCenter), room: clocked))?.maxX == 2468)
        #expect(one(Placement.frames(bar: wide, settings: menuBar(.rightOfCenter), room: clocked))?.minX == 2652)
        #expect(one(Placement.frames(bar: wide, settings: menuBar(.center), room: clocked))?.minX == 2652)
        var nudged = menuBar(.center)
        nudged.offset = -20
        #expect(one(Placement.frames(bar: wide, settings: nudged, room: clocked))?.maxX == 2468)
    }

    // clockElsewhere ignores a clock on another display and a clock that leaves the ticker alone.
    @Test func clockElsewhere() {
        let otherDisplay = CGRect(x: 6000, y: 1410, width: 160, height: 30)
        let farLeft = CGRect(x: 1000, y: 1410, width: 160, height: 30)
        let room = Room(menus: 900, items: 700, obstacles: [otherDisplay, farLeft])
        #expect(one(Placement.frames(bar: wide, settings: menuBar(.center), room: room))?.minX == 2260)
    }

    // tightShrinks fits a ticker wider than any open stretch into the widest one, and moves it to the strip below
    // the bar when even that is too narrow.
    @Test func tightShrinks() {
        let clocked = Room(menus: 900, items: 700, obstacles: [clock])
        let frame = one(Placement.frames(bar: wide, settings: menuBar(.center, width: 3000), room: clocked))
        #expect(frame?.minX == 2652)
        #expect(frame?.maxX == 4408)
        let full = Room(menus: 2400, items: 2500, obstacles: [clock])
        let strip = CGRect(x: 0, y: 1386, width: 5120, height: Placement.stripHeight)
        #expect(Placement.frames(bar: wide, settings: menuBar(.center), room: full) == [strip])
        #expect(
            Placement.frames(bar: wide, settings: menuBar(.center), room: Room(menus: 3000, items: 3000)) == [strip])
    }

    // crowdedNotchFallsBelow puts the ticker in the strip below the bar on a 13-inch notched laptop whose app menus
    // reach the notch while the store build keeps its share of the bar for status items, so it never vanishes.
    @Test func crowdedNotchFallsBelow() {
        let air = Bar(
            frame: CGRect(x: 0, y: 0, width: 1470, height: 956), height: 37,
            notch: CGRect(x: 642, y: 919, width: 186, height: 37))
        let items = Room.itemsFloor(width: air.frame.width, setting: 0)
        let roomy = Placement.frames(
            bar: air, settings: menuBar(.center, fill: true), room: Room(menus: 300, items: items))
        #expect(roomy.count == 1)
        #expect(roomy.first?.maxY == 956)
        let crowded = Placement.frames(
            bar: air, settings: menuBar(.center, fill: true), room: Room(menus: 540, items: items))
        #expect(crowded == [CGRect(x: 0, y: 919 - Placement.stripHeight, width: 1470, height: Placement.stripHeight)])
    }

    // one returns the only frame, failing when there is more than one.
    private func one(_ frames: [CGRect]) -> CGRect? {
        #expect(frames.count <= 1)
        return frames.first
    }

    // screenRect flips a window list rectangle into screen coordinates.
    @Test func screenRect() {
        let rect = Room.screenRect(CGRect(x: 2480, y: 0, width: 160, height: 30), mainHeight: 1440)
        #expect(rect == clock)
    }

    // itemsReach keeps room for the leftmost item on each display, not just the bell, and skips items off
    // every display.
    @Test func itemsReach() {
        let main = CGRect(x: 0, y: 0, width: 5120, height: 1440)
        let side = CGRect(x: 5120, y: 0, width: 1920, height: 1080)
        let bell = CGRect(x: 4700, y: 1410, width: 30, height: 30)
        let moorings = CGRect(x: 4308, y: 1410, width: 36, height: 30)
        let tucked = CGRect(x: -400, y: 1410, width: 30, height: 30)
        #expect(Room.itemsReach([bell, moorings, tucked], screens: [main, side]) == 812)
        let sideItem = CGRect(x: 6040, y: 1050, width: 30, height: 30)
        #expect(Room.itemsReach([bell, sideItem], screens: [main, side]) == 1000)
        #expect(Room.itemsReach([tucked], screens: [main]) == nil)
        #expect(Room.itemsReach([], screens: [main]) == nil)
    }

    // itemsFloor keeps a share of the display when the setting is automatic, and the setting otherwise.
    @Test func itemsFloor() {
        #expect(Room.itemsFloor(width: 1500, setting: 0) == 600)
        #expect(Room.itemsFloor(width: 5120, setting: 0) == 2048)
        #expect(Room.itemsFloor(width: 5120, setting: 1100) == 1100)
    }
}
