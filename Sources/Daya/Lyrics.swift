import Foundation

struct LyricLine: Equatable, Codable { var time: Double; var text: String }

struct LyricsResult: Codable {
    var synced: String?
    var plain: String?
    var notFound = false
}

/// LRCLIB client. Opt-in: nothing is requested unless `Lyrics.enabled`.
enum Lyrics {
    nonisolated(unsafe) static var enabled = false
    nonisolated(unsafe) static var retryAfter = Date.distantPast
    static let userAgent = "Daya/0.2 (https://github.com/monarqilabs/daya)"

    /// `[mm:ss.xx]` lines (several stamps per line allowed), `[offset:+ms]` shifts lyrics earlier when positive.
    static func parse(_ lrc: String) -> [LyricLine] {
        var out: [LyricLine] = []
        var offset = 0.0
        for raw in lrc.split(whereSeparator: \.isNewline) {
            var rest = Substring(raw.trimmingCharacters(in: .whitespaces))
            var stamps: [Double] = []
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let inner = rest[rest.index(after: rest.startIndex)..<close]
                if let t = stamp(inner) { stamps.append(t) }
                else if inner.lowercased().hasPrefix("offset:"), let ms = Double(inner.dropFirst(7).trimmingCharacters(in: .whitespaces)) { offset = ms / 1000 }
                else if !(inner.contains(":")) { break }
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            out += stamps.map { LyricLine(time: $0, text: text) }
        }
        return out.map { LyricLine(time: max(0, $0.time - offset), text: $0.text) }.sorted { $0.time < $1.time }
    }

    private static func stamp(_ s: Substring) -> Double? {
        let p = s.split(separator: ":", omittingEmptySubsequences: false)
        guard p.count == 2, let m = Double(p[0]), m >= 0, let sec = Double(p[1]), p[0].first?.isNumber == true else { return nil }
        return m * 60 + sec
    }

    /// Index of the last line with time <= position, nil before the first line.
    static func currentIndex(_ lines: [LyricLine], at pos: Double) -> Int? {
        var lo = 0, hi = lines.count
        while lo < hi { let mid = (lo + hi) / 2; if lines[mid].time <= pos { lo = mid + 1 } else { hi = mid } }
        return lo == 0 ? nil : lo - 1
    }

    static var cacheDir: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Daya/lyrics")
    }
    static func cacheFile(_ artist: String, _ title: String) -> URL {
        let k = Data("\(artist)|\(title)".lowercased().utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_").prefix(150)
        return cacheDir.appendingPathComponent(k + ".json")
    }

    /// nil = unavailable now (disabled, rate limited, network error). Negative results are cached.
    static func fetch(_ t: Track) async -> LyricsResult? {
        guard enabled else { return nil }
        let file = cacheFile(t.artist, t.title)
        if let d = try? Data(contentsOf: file), let r = try? JSONDecoder().decode(LyricsResult.self, from: d) { return r }
        guard Date() >= retryAfter else { return nil }
        var c = URLComponents(string: "https://lrclib.net/api/get")!
        c.queryItems = [.init(name: "track_name", value: t.title), .init(name: "artist_name", value: t.artist),
                        .init(name: "album_name", value: t.album), .init(name: "duration", value: String(Int(t.duration.rounded())))]
        var req = URLRequest(url: c.url!, timeoutInterval: 8)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req), let h = resp as? HTTPURLResponse else { return nil }
        var result: LyricsResult
        switch h.statusCode {
        case 200:
            let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            result = LyricsResult(synced: j?["syncedLyrics"] as? String, plain: j?["plainLyrics"] as? String)
        case 404: result = LyricsResult(notFound: true)
        case 429:
            retryAfter = Date().addingTimeInterval(Double(h.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 60)
            return nil
        default: return nil
        }
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        try? JSONEncoder().encode(result).write(to: file)
        return result
    }
}
