import Foundation

@main
struct ClaudeParserTests {
    static var failures = 0

    static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(detail.isEmpty ? "" : ": \(detail)")")
        if !ok { failures += 1 }
    }

    static func usage(_ name: String, _ raw: String, session: String, weekly: String) {
        do {
            let q = try QuotaFetcher.parse(raw)
            check(name, q.sessionPercent == 0 && q.sessionResetTime == session
                    && q.weeklyAllPercent == 10 && q.weeklyAllResetTime == weekly,
                  "\(q.sessionPercent)% [\(q.sessionResetTime)], \(q.weeklyAllPercent)% [\(q.weeklyAllResetTime)]")
        } catch {
            check(name, false, error.localizedDescription)
        }
    }

    static func error(_ name: String, _ raw: String, contains text: String) {
        do {
            _ = try QuotaFetcher.parse(raw)
            check(name, false, "expected an error")
        } catch {
            check(name, error.localizedDescription.contains(text), error.localizedDescription)
        }
    }

    @MainActor
    static func date(_ raw: String, month: Int?, day: Int?, hour: Int, minute: Int = 0) {
        guard let date = UsageStore.parseClaudeResetDate(raw) else { return check(raw, false, "nil") }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let c = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
        check(raw, (month == nil || c.month == month) && (day == nil || c.day == day)
                && c.hour == hour && c.minute == minute && date > Date(), "\(date)")
    }

    @MainActor
    static func main() throws {
        let session = "5:40pm (America/New_York)"
        let weekly = "Dec 20, 11pm (America/New_York)"
        let e = "\u{1B}["

        usage("current format",
              "\(e)3GCurrent\(e)11Gsession\r\r\n0%\(e)57Gused\r\r\nResets\(e)10G5:40pm\(e)17G(America/New_York)\(e)36G·\(e)38G8m\r\r\n"
              + "Current\(e)11Gweek\(e)16G(all\(e)21Gmodels)\r\r\n10%\r\r\nResets\(e)10GDec\(e)14G20,\(e)18G11pm\(e)23G(America/New_York)\(e)42G·\(e)44Gday\r\r\n",
              session: session, weekly: weekly)
        usage("letters lost to redraws",
              "Currnt sesion\r\n0% used\r\nReets 5:40pm (America/New_York) · 8m of 5h\r\n"
              + "Currnt wek (all modls)\r\n10% used\r\nReets Dec 20, 11pm (America/New_York) · day 3 of 7\r\n",
              session: session, weekly: weekly)
        usage("older format",
              "Currentsession\r\n0%used\r\nResets5:40pm(America/New_York)\r\n"
              + "Currentweek(allmodels)\r\n10%used\r\nResetsNov29at11pm(America/New_York)\r\n",
              session: session, weekly: "Nov 29 at 11pm (America/New_York)")
        usage("startup dialogs before the panel",
              "No, exit\r\n❯ Yes, I trust this folder\r\nenter to confirm · esc to cancel\r\n"
              + "Current session\r\n0% used\r\nResets 5:40pm (America/New_York)\r\n"
              + "Current week (all models)\r\n10% used\r\nResets Dec 20, 11pm (America/New_York)\r\nesc to close\r\n",
              session: session, weekly: weekly)
        error("trust exit","Claude Code didn't start because this folder isn't trusted.\r\n", contains: "trust prompt")
        error("unrelated output", "Currently no sessions this week\r\n", contains: "no Current* section markers")

        date(weekly, month: 12, day: 20, hour: 23)
        date("Nov 29 at 11pm (America/New_York)", month: 11, day: 29, hour: 23)
        date("Dec 20, 11:30pm (America/New_York)", month: 12, day: 20, hour: 23, minute: 30)
        date(session, month: nil, day: nil, hour: 17, minute: 40)

        // Optional: a directory of raw claude_*.raw captures.
        if CommandLine.arguments.count > 1 {
            let dir = URL(fileURLWithPath: CommandLine.arguments[1])
            for file in try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()
            where file.hasSuffix(".raw") {
                let raw = try String(contentsOf: dir.appendingPathComponent(file), encoding: .utf8)
                if file.contains("declined") {
                    error(file, raw, contains: "trust prompt")
                } else {
                    usage(file, raw, session: session, weekly: weekly)
                }
            }
        }
        exit(failures == 0 ? 0 : 1)
    }
}
