import Foundation
import Darwin
import UIKit

/// Raw CPU tick counters for one core. The kernel keeps these as 32-bit
/// values that wrap around, so deltas use wrapping subtraction.
struct CPUTicks {
    var user: UInt32
    var system: UInt32
    var idle: UInt32
    var nice: UInt32

    /// Busy and total ticks elapsed since an earlier reading.
    func delta(since old: CPUTicks) -> (busy: UInt64, total: UInt64) {
        let u = UInt64(user &- old.user)
        let s = UInt64(system &- old.system)
        let n = UInt64(nice &- old.nice)
        let i = UInt64(idle &- old.idle)
        let busy = u + s + n
        return (busy, busy + i)
    }
}

struct MemoryInfo {
    var used: UInt64
    var total: UInt64
    var wired: UInt64
    var compressed: UInt64
    var appFootprint: UInt64

    var fraction: Double { total == 0 ? 0 : Double(used) / Double(total) }
}

struct NetCounters {
    var wifiIn: UInt64 = 0
    var wifiOut: UInt64 = 0
    var cellIn: UInt64 = 0
    var cellOut: UInt64 = 0

    var totalIn: UInt64 { wifiIn + cellIn }
    var totalOut: UInt64 { wifiOut + cellOut }
}

/// Reads device-wide figures through public system calls that iOS allows
/// inside the app sandbox. None of these can see other apps individually.
enum SystemReader {

    // MARK: CPU

    static func cpuTicks() -> [CPUTicks] {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0

        let kr = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard kr == KERN_SUCCESS, let info else { return [] }
        defer {
            let size = vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        var result: [CPUTicks] = []
        result.reserveCapacity(Int(cpuCount))
        for core in 0..<Int(cpuCount) {
            let base = Int(CPU_STATE_MAX) * core
            let user = UInt32(bitPattern: info[base + Int(CPU_STATE_USER)])
            let system = UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)])
            let idle = UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)])
            let nice = UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])
            result.append(CPUTicks(user: user, system: system, idle: idle, nice: nice))
        }
        return result
    }

    // MARK: Memory

    static func memory() -> MemoryInfo? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &stats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return nil }

        let page = UInt64(vm_kernel_page_size)
        let total = ProcessInfo.processInfo.physicalMemory
        let wired = UInt64(stats.wire_count) * page
        let active = UInt64(stats.active_count) * page
        let compressed = UInt64(stats.compressor_page_count) * page
        let used = min(total, wired + active + compressed)

        return MemoryInfo(used: used, total: total, wired: wired,
                          compressed: compressed, appFootprint: appFootprint())
    }

    /// Memory used by this app itself (what iOS counts against it).
    static func appFootprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return kr == KERN_SUCCESS ? info.phys_footprint : 0
    }

    // MARK: Storage

    static func storage() -> (total: Int64, free: Int64)? {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? url.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let free = values.volumeAvailableCapacityForImportantUsage else { return nil }
        return (Int64(total), free)
    }

    // MARK: Network

    static func network() -> NetCounters {
        var counters = NetCounters()
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return counters }
        defer { freeifaddrs(head) }

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let ifa = cursor {
            cursor = ifa.pointee.ifa_next
            guard let addr = ifa.pointee.ifa_addr,
                  addr.pointee.sa_family == UInt8(AF_LINK),
                  let raw = ifa.pointee.ifa_data else { continue }

            let data = raw.assumingMemoryBound(to: if_data.self).pointee
            let name = String(cString: ifa.pointee.ifa_name)
            if name.hasPrefix("en") {
                counters.wifiIn += UInt64(data.ifi_ibytes)
                counters.wifiOut += UInt64(data.ifi_obytes)
            } else if name.hasPrefix("pdp_ip") {
                counters.cellIn += UInt64(data.ifi_ibytes)
                counters.cellOut += UInt64(data.ifi_obytes)
            }
        }
        return counters
    }

    // MARK: Device

    static func modelIdentifier() -> String {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "Simulator"
        #else
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { bytes in
            String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        #endif
    }
}
