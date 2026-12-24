import AppKit
import Foundation

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var statusMenuItem: NSMenuItem!
    private var urlMenuItem: NSMenuItem!
    private var nodeProcess: Process?
    private var healthTimer: Timer?

    private let configPath: String = {
        if let envCfg = ProcessInfo.processInfo.environment["AGY_BRIDGE_CONFIG"], !envCfg.isEmpty {
            return envCfg
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".agy-assist-bridge.json").path
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.title = "A"
            button.toolTip = "Antigravity Assist Bridge"
        }

        let menu = NSMenu()
        statusMenuItem = NSMenuItem(title: "Antigravity: Checking...", action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        urlMenuItem = NSMenuItem(title: "URL: " + getBridgeUrl(), action: nil, keyEquivalent: "")
        urlMenuItem.isEnabled = false

        menu.addItem(statusMenuItem)
        menu.addItem(urlMenuItem)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Copy Bridge URL", action: #selector(copyUrl), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Copy Bearer Token", action: #selector(copyToken), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Copy Bridge URL & Token", action: #selector(copyBoth), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Reset Bearer Token", action: #selector(resetToken), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))

        statusItem.menu = menu

        startBridgeProcess(extraArgs: [])
        healthTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            self?.updateHealth()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.updateHealth()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopBridgeProcess()
    }

    private func findNodeExecutable() -> String? {
        let candidates = [
            "/opt/homebrew/bin/node",
            "/usr/local/bin/node",
            "/usr/bin/node"
        ]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    private func serverScriptPath() -> String? {
        if let resPath = Bundle.main.resourcePath {
            let bundled = (resPath as NSString).appendingPathComponent("server.mjs")
            if FileManager.default.fileExists(atPath: bundled) {
                return bundled
            }
        }
        let sibling = (Bundle.main.bundlePath as NSString).deletingLastPathComponent
        let local = (sibling as NSString).appendingPathComponent("server.mjs")
        return FileManager.default.fileExists(atPath: local) ? local : nil
    }

    private func startBridgeProcess(extraArgs: [String]) {
        stopBridgeProcess()
        guard let nodePath = findNodeExecutable() else {
            let alert = NSAlert()
            alert.messageText = "Node.js 18+ Required"
            alert.informativeText = "Antigravity Assist Bridge requires Node.js 18+ installed (e.g. via Homebrew or nodejs.org).\n\nOpen https://nodejs.org/en/download now?"
            alert.alertStyle = .critical
            alert.addButton(withTitle: "Open Download Page")
            alert.addButton(withTitle: "Quit")
            if alert.runModal() == .alertFirstButtonReturn {
                if let url = URL(string: "https://nodejs.org/en/download") {
                    NSWorkspace.shared.open(url)
                }
            }
            NSApp.terminate(nil)
            return
        }

        guard let script = serverScriptPath() else {
            let alert = NSAlert()
            alert.messageText = "Missing server.mjs"
            alert.informativeText = "Could not locate server.mjs inside the application bundle."
            alert.alertStyle = .critical
            alert.runModal()
            NSApp.terminate(nil)
            return
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: nodePath)
        proc.arguments = [script] + extraArgs
        proc.currentDirectoryURL = URL(fileURLWithPath: (script as NSString).deletingLastPathComponent)
        var env = ProcessInfo.processInfo.environment
        let extraPath = "/opt/homebrew/bin:/usr/local/bin:\(FileManager.default.homeDirectoryForCurrentUser.path)/.local/bin"
        env["PATH"] = "\(extraPath):\(env["PATH"] ?? "/usr/bin:/bin")"
        proc.environment = env

        do {
            try proc.run()
            nodeProcess = proc
        } catch {
            let alert = NSAlert()
            alert.messageText = "Failed to Start Bridge"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    private func stopBridgeProcess() {
        if let proc = nodeProcess, proc.isRunning {
            proc.terminate()
        }
        nodeProcess = nil
    }

    private func readConfig() -> [String: Any]? {
        guard let data = FileManager.default.contents(atPath: configPath) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private func getPort() -> Int {
        if let port = readConfig()?["port"] as? Int, port > 0 { return port }
        return 8766
    }

    private func getToken() -> String? {
        return readConfig()?["token"] as? String
    }

    private func getLanIp() -> String {
        var address = "127.0.0.1"
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&ifaddr) == 0, let first = ifaddr {
            var ptr: UnsafeMutablePointer<ifaddrs>? = first
            while let cur = ptr {
                let flags = Int32(cur.pointee.ifa_flags)
                let addr = cur.pointee.ifa_addr.pointee
                if (flags & (IFF_UP | IFF_RUNNING | IFF_LOOPBACK)) == (IFF_UP | IFF_RUNNING),
                   addr.sa_family == UInt8(AF_INET) {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(cur.pointee.ifa_addr, socklen_t(addr.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                        let ip = String(cString: hostname)
                        if !ip.hasPrefix("169.254.") {
                            address = ip
                            break
                        }
                    }
                }
                ptr = cur.pointee.ifa_next
            }
            freeifaddrs(ifaddr)
        }
        return address
    }

    private func getBridgeUrl() -> String {
        return "http://\(getLanIp()):\(getPort())"
    }

    private func copyToClipboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    @objc private func copyUrl() {
        copyToClipboard(getBridgeUrl())
    }

    @objc private func copyToken() {
        if let tok = getToken() { copyToClipboard(tok) }
    }

    @objc private func copyBoth() {
        let url = getBridgeUrl()
        let tok = getToken() ?? "(not found)"
        copyToClipboard("Bridge URL: \(url)\nBearer Token: \(tok)")
    }

    @objc private func resetToken() {
        let alert = NSAlert()
        alert.messageText = "Reset Bearer Token?"
        alert.informativeText = "Generate a new Bearer token? You will need to update it in Home Assistant."
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            startBridgeProcess(extraArgs: ["--reset-token"])
        }
    }

    @objc private func quitApp() {
        healthTimer?.invalidate()
        stopBridgeProcess()
        NSApp.terminate(nil)
    }

    private func updateHealth() {
        let port = getPort()
        urlMenuItem.title = "URL: " + getBridgeUrl()
        guard let url = URL(string: "http://127.0.0.1:\(port)/health") else { return }
        var req = URLRequest(url: url, timeoutInterval: 2.0)
        req.httpMethod = "GET"
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            var connected = false
            if let data = data,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let running = json["antigravity_running"] as? Bool {
                connected = running
            }
            DispatchQueue.main.async {
                self?.statusMenuItem.title = connected ? "Antigravity: Connected" : "Antigravity: Not running"
                self?.statusItem.button?.title = connected ? "A●" : "A"
            }
        }.resume()
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
