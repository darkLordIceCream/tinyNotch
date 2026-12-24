import Foundation
import TinyNotchCore

@main
struct AppMain {
    static func main() {
        if CommandLine.arguments.contains("--self-check") {
            let payload: [String: Any] = [
                "ok": true,
                "version": TinyNotchVersion.current
            ]
            if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
               let json = String(data: data, encoding: .utf8) {
                print(json)
            }
            return
        }
        print("TinyNotch \(TinyNotchVersion.current)")
    }
}
