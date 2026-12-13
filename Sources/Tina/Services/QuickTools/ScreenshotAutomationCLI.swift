// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

/// A local bootstrap-session port. Only the running app owns permissions and
/// performs actions. The command process never starts the app or loads settings.
final class ScreenshotAutomationCLI {
    private static var name: CFString { "Tina.Screenshot.\(getuid())" as CFString }
    private var port: CFMessagePort?

    func listen(_ enabled: Bool) -> Bool {
        if !enabled {
            if let port { CFMessagePortInvalidate(port) }
            port = nil
            return true
        }
        if port != nil { return true }
        guard let local = CFMessagePortCreateLocal(nil, Self.name, { _, _, data, _ in
            guard let data, CFDataGetLength(data) <= 256,
                  let action = String(data: data as Data, encoding: .utf8) else { return nil }
            let reply = ScreenshotAutomation.shared.invoke(action: action)
            return .passRetained(Data(reply.utf8) as CFData)
        }, nil, nil) else { return false }
        port = local
        CFMessagePortSetDispatchQueue(local, .main)
        return true
    }

    static func run(_ args: [String]) -> Never {
        let wait = args.last == "--wait"
        var request = args.dropLast(wait ? 1 : 0).joined(separator: " ")
        guard let command = ScreenshotAutomationCommand(request),
              !wait || args.first == "run" else {
            print(#"{"state":"invalid"}"#)
            exit(64)
        }
        var timeout = 5.0
        if case .run(_, let seconds) = command { timeout += seconds }
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            var response: Unmanaged<CFData>?
            guard let peer = CFMessagePortCreateRemote(nil, name),
                  CFMessagePortSendRequest(peer, 1, Data(request.utf8) as CFData, 2, 3,
                                           CFRunLoopMode.defaultMode.rawValue, &response) == kCFMessagePortSuccess,
                  let data = response?.takeRetainedValue() as Data?,
                  let reply = String(data: data, encoding: .utf8) else { break }
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let state = json?["state"] as? String
            guard wait, state == "running", let id = json?["id"] as? String,
                  UUID(uuidString: id) != nil else {
                print(reply)
                exit(["running", "success", nil].contains(state) ? 0 : 1)
            }
            request = "status " + id
            Thread.sleep(forTimeInterval: 0.2)
        }
        print(#"{"state":"unavailable"}"#)
        exit(69)
    }
}
