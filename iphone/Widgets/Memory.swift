import Darwin

// Memory reads how much memory the widget uses, so a read of the feeds can stop before iOS ends the widget
// for using too much.
enum Memory {
    // ceiling is the most the widget may use before a read stops, under the common 30 MB widget limit.
    static let ceiling: UInt64 = 22 << 20
    // floor is the least room left under the system's limit before a read stops.
    static let floor: UInt64 = 8 << 20

    // tight reports whether the widget uses more than ceiling, or has less than floor left under its limit.
    // A remaining of 0 means the system did not say, and counts as room.
    static var tight: Bool {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            return false
        }
        let remaining = info.limit_bytes_remaining
        return info.phys_footprint > ceiling || (remaining > 0 && remaining < floor)
    }
}
