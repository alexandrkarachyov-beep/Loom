import Foundation

func stage(_ name: String) {
    FileHandle.standardError.write(Data((name + "\n").utf8))
}

let mode = CommandLine.arguments[1]
let locale = Locale(identifier: CommandLine.arguments[2])
let zoneName = CommandLine.arguments[3]
stage("ZONE \(zoneName) \(locale.identifier) \(mode)")
guard let zone = TimeZone(identifier: zoneName), let gmt = TimeZone(secondsFromGMT: 0) else { exit(2) }
var local = Calendar(identifier: .gregorian)
local.timeZone = zone
var utc = local
utc.timeZone = gmt
stage("CALENDAR")
guard let now = local.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 18)),
      let date = local.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 15)) else { exit(3) }
let fields: Set<Calendar.Component> = [.year, .month, .day]
guard let anchor = utc.date(from: local.dateComponents(fields, from: date)),
      let today = utc.date(from: local.dateComponents(fields, from: now)) else { exit(4) }
stage("DAY \(utc.dateComponents([.day], from: today, to: anchor).day ?? 99)")
func text(_ time: DateFormatter.Style) -> String {
    let f = DateFormatter()
    f.locale = locale
    f.timeZone = mode == "fixed" ? TimeZone(secondsFromGMT: zone.secondsFromGMT(for: date)) : zone
    f.dateStyle = .medium
    f.timeStyle = time
    stage("STRING")
    return f.string(from: date)
}
if ["clock", "fixed", "both"].contains(mode) {
    stage("CLOCK")
    stage(text(.short))
    stage(text(.none))
}
if mode == "style" {
    stage("STYLE")
    stage(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, calendar: local, timeZone: zone).format(date))
}
if ["names", "normal", "both"].contains(mode) {
    for distance in [0, -1, 1, -2, 2] {
        let near = anchor.addingTimeInterval(Double(distance) * 86400)
        stage("NAME \(distance)")
        let style = Date.AnchoredRelativeFormatStyle(anchor: near, allowedFields: [.day], presentation: .named, unitsStyle: .wide, locale: locale, calendar: utc, capitalizationContext: mode == "normal" ? .unknown : .beginningOfSentence)
        stage("FORMAT")
        let name = style.format(today)
        stage(name)
        if mode == "both" {
            let full = text(.short)
            if let range = full.range(of: text(.none)) { stage(full.replacingCharacters(in: range, with: name)) }
        }
    }
}
stage("FINISHED")
