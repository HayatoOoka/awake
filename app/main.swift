// Awake - スリープ抑止（~/.local/bin/awake）の状態をメニューバーに表示し、クリックで切り替える。
//
// 左クリック: 有効／無効を切り替える。
// 右クリック（または control + クリック）: メニュー（終了など）。
// アプリを終了しても、スリープ抑止の状態は変わらない（抑止は別プロセスの caffeinate が持つ）。
//
// 作り直すとき: リポジトリの install.sh を実行する（ビルド・署名・起動し直しまで行う）。
import AppKit
import Darwin

let home = NSHomeDirectory()
let awakeScript = home + "/.local/bin/awake"
let pidFile = home + "/Library/Caches/awake/pid"
/// 設定の印。ファイルがあるときがオフ（awake スクリプトの NOSTART / NORELEASE と同じ場所）。
let noStartFlag = home + "/Library/Caches/awake/no-auto-start"
let noReleaseFlag = home + "/Library/Caches/awake/no-auto-release"
/// 何回の見直し（2 秒おき）ごとに「Claude が動いていたら有効にする」を確かめるか。15 回 = 30 秒。
let ensureEvery = 15

/// スリープ抑止が有効かどうか。
/// 判定は awake スクリプトの running_pid と同じ（記録された PID が /usr/bin/caffeinate であること）。
/// 2 秒ごとに呼ぶので、スクリプトを起動せずにここで直接確かめる。
func isAwakeOn() -> Bool {
    guard let text = try? String(contentsOfFile: pidFile, encoding: .utf8),
          let pid = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)),
          pid > 0
    else { return false }
    var buffer = [CChar](repeating: 0, count: 4096)
    guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return false }
    return String(cString: buffer) == "/usr/bin/caffeinate"
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var timer: Timer?
    private var shown: Bool?
    private var ticks = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let button = item.button {
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        runAwake(["ensure"])
        refresh()
        // ターミナルや自動の切り替えにも追従するよう、定期的に見直す。
        timer = Timer.scheduledTimer(
            timeInterval: 2, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
    }

    @objc private func tick() {
        ticks += 1
        if ticks >= ensureEvery {
            ticks = 0
            // Claude が動き続けていて、まだ有効でなければ有効にする（数え方と判断はスクリプト側）。
            runAwake(["ensure"])
        }
        refresh()
    }

    private func refresh() {
        let on = isAwakeOn()
        guard on != shown, let button = item.button else { return }
        shown = on
        let label = on ? "スリープ抑止: 有効" : "スリープ抑止: 無効"
        let symbol = on ? "cup.and.saucer.fill" : "moon.zzz"
        if let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label) {
            image.isTemplate = true
            button.image = image
            button.title = ""
        } else {
            button.image = nil
            button.title = on ? "ON" : "off"
        }
        button.toolTip = label + (on ? "（クリックで解除）" : "（クリックで有効）")
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        let wantsMenu = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true
        if wantsMenu {
            showMenu()
        } else {
            toggle()
        }
    }

    /// awake スクリプトを呼んで、終わるまで待つ。
    /// 出力を端末以外に向けているので、切り替えの結果はスクリプト側が通知でも出す。
    private func runAwake(_ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: awakeScript)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            NSSound.beep()
            return
        }
        process.waitUntilExit()
    }

    @objc private func toggle() {
        runAwake(["toggle"])
        refresh()
    }

    @objc private func toggleAutoStart() {
        let isOn = !FileManager.default.fileExists(atPath: noStartFlag)
        runAwake(["auto-start", isOn ? "off" : "on"])
    }

    @objc private func toggleAutoRelease() {
        let isOn = !FileManager.default.fileExists(atPath: noReleaseFlag)
        runAwake(["auto-release", isOn ? "off" : "on"])
    }

    private func showMenu() {
        let menu = NSMenu()
        let state = NSMenuItem(
            title: isAwakeOn() ? "スリープ抑止: 有効" : "スリープ抑止: 無効",
            action: nil, keyEquivalent: "")
        state.isEnabled = false
        menu.addItem(state)
        let toggleItem = NSMenuItem(title: "切り替える", action: #selector(toggle), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)
        menu.addItem(.separator())
        let startItem = NSMenuItem(
            title: "Claude が 20 分動き続けたら自動で有効にする",
            action: #selector(toggleAutoStart), keyEquivalent: "")
        startItem.target = self
        startItem.state = FileManager.default.fileExists(atPath: noStartFlag) ? .off : .on
        menu.addItem(startItem)
        let releaseItem = NSMenuItem(
            title: "Claude の動きが 30 分止まったら自動で解除する",
            action: #selector(toggleAutoRelease), keyEquivalent: "")
        releaseItem.target = self
        releaseItem.state = FileManager.default.fileExists(atPath: noReleaseFlag) ? .off : .on
        menu.addItem(releaseItem)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(
            title: "Awake を終了（抑止の状態はそのまま）", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        // メニューを一時的に付けて開き、閉じたら外す（左クリックを切り替えに使うため）。
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

// 動作確認用: 状態の判定だけを表示して終わる。
if CommandLine.arguments.contains("--state") {
    print(isAwakeOn() ? "on" : "off")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
