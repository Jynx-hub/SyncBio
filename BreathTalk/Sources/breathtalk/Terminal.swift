import Darwin
import Foundation

/// Raw keyboard mode and the alternate screen, always restored on exit or Ctrl-C.
enum Terminal {
    nonisolated(unsafe) private static var original: termios?
    nonisolated(unsafe) private static var altScreen = false
    nonisolated(unsafe) private static var signalSource: DispatchSourceSignal?

    static var isInteractive: Bool { isatty(STDOUT_FILENO) == 1 }

    /// Keys arrive one byte at a time, unechoed. Ctrl-C still interrupts.
    static func enableRawInput() {
        guard isatty(STDIN_FILENO) == 1 else { return }
        var raw = termios()
        tcgetattr(STDIN_FILENO, &raw)
        original = raw
        raw.c_lflag &= ~tcflag_t(ICANON | ECHO)
        withUnsafeMutableBytes(of: &raw.c_cc) { cc in
            cc[Int(VMIN)] = 1
            cc[Int(VTIME)] = 0
        }
        tcsetattr(STDIN_FILENO, TCSAFLUSH, &raw)
        installInterruptHandler()
    }

    static func enterAltScreen() {
        guard isInteractive else { return }
        altScreen = true
        write("\u{1B}[?1049h\u{1B}[?25l")
        installInterruptHandler()
    }

    static func restore() {
        if var saved = original {
            tcsetattr(STDIN_FILENO, TCSAFLUSH, &saved)
            original = nil
        }
        if altScreen {
            write("\u{1B}[?25h\u{1B}[?1049l")
            altScreen = false
        }
    }

    static func write(_ text: String) {
        FileHandle.standardOutput.write(Data(text.utf8))
    }

    private static func installInterruptHandler() {
        guard signalSource == nil else { return }
        signal(SIGINT, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        source.setEventHandler {
            restore()
            exit(130)
        }
        source.resume()
        signalSource = source
    }
}
