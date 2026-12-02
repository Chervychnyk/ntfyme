// Assert-based checks for the security-relevant logic in ntfyme/Models.swift.
// Run: Tests/run.sh  (compiles Models.swift + this file with swiftc, no Xcode project needed)
import Foundation

@main
struct ModelsChecks {
    static func main() {
        let sub = Subscription(topic: "alerts", serverURL: "https://ntfy.example.com/", token: "tk_secret")
        let def = "https://ntfy.sh"
        func tok(_ s: String) -> String? { sub.token(for: URL(string: s)!, default: def) }

        // Token only goes to the subscription's own server.
        check(tok("https://ntfy.example.com/file/abc.png") == "tk_secret", "same origin gets token")
        check(tok("https://NTFY.example.com/file/abc.png") == "tk_secret", "host match is case-insensitive")
        check(tok("https://evil.example/x.png") == nil, "other host gets no token")
        check(tok("https://ntfy.example.com.evil.example/x.png") == nil, "suffix host gets no token")
        check(tok("http://ntfy.example.com/file/abc.png") == nil, "scheme downgrade gets no token")
        check(tok("https://ntfy.example.com:8443/x.png") == nil, "other port gets no token")
        let noOverride = Subscription(topic: "t", serverURL: nil, token: "tk")
        check(noOverride.token(for: URL(string: "https://ntfy.sh/file/a")!, default: def) == "tk", "default server gets token")

        // Only web and mail links may be opened.
        for ok in ["https://a.b", "http://a.b", "mailto:x@y.z"] {
            check(URL(string: ok)!.isSafeToOpen, "\(ok) is openable")
        }
        for bad in ["file:///Applications/Calculator.app", "x-apple.systempreferences:", "ssh://h", "javascript:alert(1)"] {
            check(!URL(string: bad)!.isSafeToOpen, "\(bad) is blocked")
        }

        // Attachment names can't escape the download folder.
        func name(_ n: String) -> String { NtfyAttachment(name: n, url: "https://a/b").safeFileName }
        check(name("photo.jpg") == "photo.jpg", "plain name kept")
        check(name("../../Library/Preferences/x.plist") == "x.plist", "traversal stripped")
        check(name("/etc/passwd") == "passwd", "absolute path stripped")
        for n in ["", ".", "..", "/"] { check(name(n) == "attachment", "'\(n)' falls back") }

        // A real ntfy stream line decodes; local-only fields default.
        let line = #"{"id":"sPs71M8A2T","time":1643935928,"event":"message","topic":"alerts","message":"Disk full","priority":5,"tags":["warning"],"attachment":{"name":"a.png","url":"https://ntfy.sh/file/a.png","type":"image/png","size":10}}"#
        let msg = try! JSONDecoder().decode(NtfyMessage.self, from: Data(line.utf8))
        check(msg.id == "sPs71M8A2T" && msg.priorityLevel == .max && !msg.read && msg.attachment?.isImage == true, "stream line decodes")

        // Body links: web links become tappable, file links don't.
        let body = NtfyMessage(id: "1", time: 0, topic: "t", message: "see https://ntfy.sh and file:///etc/hosts", title: nil)
        let links = body.displayBodyAttributed.runs.compactMap(\.link)
        check(links.allSatisfy(\.isSafeToOpen) && links.contains { $0.host == "ntfy.sh" }, "only safe body links")

        // Topic is percent-encoded into the stream URL.
        let spaced = Subscription(topic: "my topic", serverURL: nil)
        check(spaced.streamURL(default: "https://ntfy.sh/")?.absoluteString == "https://ntfy.sh/my%20topic/json", "stream URL encodes topic")

        print(failures == 0 ? "All model checks passed." : "\(failures) check(s) FAILED")
        exit(failures == 0 ? 0 : 1)
    }

    nonisolated(unsafe) static var failures = 0
    static func check(_ ok: Bool, _ what: String) {
        if !ok { failures += 1; print("FAIL: \(what)") }
    }
}
