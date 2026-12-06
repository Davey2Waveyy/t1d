import Foundation

// Asserts for ios/App/Shared/GlucoseLogic.swift. Run: scripts/ios-check-logic.sh
var failures = 0
func check(_ ok: Bool, _ msg: String, line: Int = #line) { if !ok { failures += 1; print("FAIL line \(line): \(msg)") } }

let t0: Double = 1_700_000_000_000
let json = """
[{"WT":"Date(\(Int(t0)))","ST":"Date(\(Int(t0)))","Value":112,"Trend":"Flat"},
 {"WT":"/Date(\(Int(t0 - 300_000))-0500)/","Value":106,"Trend":4},
 {"WT":"Date(\(Int(t0 - 4 * 3_600_000)))","Value":250,"Trend":"SingleUp"}]
""".data(using: .utf8)!
let rs = GlucoseLogic.parseReadings(json)!
check(rs.count == 3, "parse count")
check(rs[0].mgdl == 112 && rs[0].trend == "Flat", "newest first")
check(rs[1].trend == "Flat", "numeric trend 4 -> Flat")
check(GlucoseLogic.parseDexcomDate("Date(1000)") == Date(timeIntervalSince1970: 1), "date parse")
check(GlucoseLogic.parseReadings("\"uuid\"".data(using: .utf8)!) == nil, "non-array -> nil")

check(GlucoseLogic.format(112, .mmol) == "6.2", "mmol one decimal: \(GlucoseLogic.format(112, .mmol))")
check(GlucoseLogic.format(112.4, .mgdl) == "112", "mgdl")
check(GlucoseLogic.formatDelta(6, .mgdl) == "+6", "delta mgdl")
check(GlucoseLogic.formatDelta(-9, .mmol) == "−0.5", "delta mmol: \(GlucoseLogic.formatDelta(-9, .mmol))")
check(GlucoseLogic.formatDelta(0, .mmol) == "±0.0", "delta zero")
check(GlucoseLogic.formatDelta(nil, .mmol) == "", "delta nil")

check(GlucoseLogic.state(50, low: 70, high: 180).word == "Urgent low", "urgent")
check(GlucoseLogic.state(65, low: 70, high: 180).state == .low, "low")
check(GlucoseLogic.state(200, low: 70, high: 180).state == .high, "high")
check(GlucoseLogic.state(120, low: 70, high: 180).state == .normal, "normal")
check(GlucoseLogic.state(75, low: 80, high: 180).state == .low, "custom low")

let now = Date(timeIntervalSince1970: t0 / 1000 + 120)
let s = GlucoseLogic.summarize(rs, now: now)!
check(!s.stale && s.arrow == "→" && s.delta == 6, "fresh summary")
check(s.last3h.count == 2 && s.last3h.first!.mgdl == 106, "3h oldest first")
let stale = GlucoseLogic.summarize(rs, now: now.addingTimeInterval(20 * 60))!
check(stale.stale && stale.arrow == "" && stale.delta == nil, "stale hides arrow/delta")
check(GlucoseLogic.summarize([], now: now) == nil, "empty")

check(GlucoseLogic.ago(now, now: now) == "now" && GlucoseLogic.ago(now.addingTimeInterval(-125 * 60), now: now) == "2 h 5 min", "ago")
check(GlucoseLogic.isAuthError("SSO_AuthenticatePasswordInvalid") && GlucoseLogic.isAuthError("AccountPasswordInvalid"), "auth err")
check(GlucoseLogic.isAuthError("InvalidArgument"), "auth err matches JS list")
check(!GlucoseLogic.isAuthError("SessionNotValid") && GlucoseLogic.isSessionError("SessionIdNotFound"), "session err")

print(failures == 0 ? "logic check: all passed" : "logic check: \(failures) failed")
exit(failures == 0 ? 0 : 1)
