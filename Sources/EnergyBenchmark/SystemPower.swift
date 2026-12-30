import Foundation
import IOKit

/// Power drawn by the whole Mac, in watts, read from the system controller (SMC key `PSTR`).
/// Needs no administrator right. Works on battery and on the charger.
final class SystemPower {
    private var connection: io_connect_t = 0

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS, read() != nil
        else { return nil }
    }

    deinit { if connection != 0 { IOServiceClose(connection) } }

    func read() -> Double? {
        // Undocumented 80-byte structure: key at 0, value size at 28, result at 40, command at 42,
        // value at 48.
        let readInfo: UInt8 = 9, readValue: UInt8 = 5
        var input = [UInt8](repeating: 0, count: 80)
        input.replaceSubrange(0..<4, with: "PSTR".utf8.reversed())
        input[42] = readInfo
        guard let info = call(input) else { return nil }
        input.replaceSubrange(28..<32, with: info[28..<32])
        input[42] = readValue
        guard let output = call(input) else { return nil }
        let bits = (0..<4).reduce(UInt32(0)) { $0 | UInt32(output[48 + $1]) << (8 * UInt32($1)) }
        return Double(Float(bitPattern: bits))
    }

    private func call(_ input: [UInt8]) -> [UInt8]? {
        var output = [UInt8](repeating: 0, count: 80)
        var size = output.count
        let status = IOConnectCallStructMethod(connection, 2, input, input.count, &output, &size)
        return status == KERN_SUCCESS && output[40] == 0 ? output : nil
    }
}
