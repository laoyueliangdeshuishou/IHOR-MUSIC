import Foundation

struct LyricLine: Identifiable, Equatable {
    let id: Int
    let time: TimeInterval
    let text: String
}

enum LyricsService {
    static func parse(_ source: String) -> [LyricLine] {
        let pattern = #"\[(\d{1,2}):(\d{2})(?:[.](\d{1,3}))?\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var result: [LyricLine] = []
        for line in source.components(separatedBy: .newlines) {
            let range = NSRange(line.startIndex..., in: line)
            let matches = regex.matches(in: line, range: range)
            guard !matches.isEmpty else { continue }
            let lyric = regex.stringByReplacingMatches(in: line, range: range, withTemplate: "").trimmingCharacters(in: .whitespacesAndNewlines)
            for match in matches {
                guard let mr = Range(match.range(at: 1), in: line), let sr = Range(match.range(at: 2), in: line),
                      let minutes = Double(line[mr]), let seconds = Double(line[sr]) else { continue }
                var fraction = 0.0
                if let fr = Range(match.range(at: 3), in: line) {
                    let digits = String(line[fr])
                    fraction = (Double(digits) ?? 0) / pow(10, Double(digits.count))
                }
                result.append(LyricLine(id: result.count, time: minutes * 60 + seconds + fraction, text: lyric))
            }
        }
        return result.sorted { $0.time < $1.time }
    }

    static func load(for track: Track) -> [LyricLine] {
        guard let name = track.lyricsFileName,
              let text = try? String(contentsOf: MusicLibrary.lyricsDirectory.appendingPathComponent(name), encoding: .utf8) else { return [] }
        let synced = parse(text)
        if !synced.isEmpty { return synced }
        return text.components(separatedBy: .newlines).enumerated().compactMap { index, line in
            let value = line.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : LyricLine(id: index, time: 0, text: value)
        }
    }
}
