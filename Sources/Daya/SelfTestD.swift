#if DEBUG
import Foundation

extension SelfTest {
    @MainActor static func laneD(_ check: (Bool, String) -> Void) {
        // LRC
        let l = Lyrics.parse("[ar:x]\n[00:12.50]b\n[00:01.00][01:02.25]a\n[00:05]\nplain")
        check(l.map(\.text) == ["a", "", "b", "a"] && l.map(\.time) == [1, 5, 12.5, 62.25], "LRC parse: multi-stamp, sorted, metadata skipped")
        let o = Lyrics.parse("[offset:+500]\n[00:01.00]a")
        check(o.first?.time == 0.5, "LRC offset shifts earlier")
        check(Lyrics.parse("").isEmpty, "LRC empty")
        check(Lyrics.currentIndex(l, at: 0.5) == nil, "lyric search before first = nil")
        check(Lyrics.currentIndex(l, at: 1) == 0 && Lyrics.currentIndex(l, at: 12.4) == 1 && Lyrics.currentIndex(l, at: 999) == 3, "lyric search edges")
        check(Lyrics.currentIndex([], at: 3) == nil, "lyric search empty")
        // closed size
        let n = IslandLogic.closed(safeTop: 38, left: CGRect(x: 0, y: 0, width: 660, height: 38), right: CGRect(x: 0, y: 0, width: 660, height: 38), screenWidth: 1512)
        check(n.size == CGSize(width: 192, height: 38) && n.topGap == 0, "notch screen hugs notch")
        let p = IslandLogic.closed(safeTop: 0, left: nil, right: nil, screenWidth: 1440)
        check(p.size == CGSize(width: 185, height: 32) && p.topGap == 6, "no-notch floating pill 185x32 @6")
        // state machine
        typealias L = IslandLogic
        var s = IslandState.idle
        s = L.next(s, .playbackStarted, playing: true); check(s == .compact, "idle -> compact on playback")
        s = L.next(s, .hoverDwell, playing: true); check(s == .expanded, "compact -> expanded on hover")
        s = L.next(s, .hoverExit, playing: false); check(s == .idle, "expanded -> idle on exit, nothing playing")
        check(L.next(.expanded, .esc, playing: true) == .compact && L.next(.idle, .tap, playing: false) == .expanded, "esc / tap")
        check(L.next(.card, .hoverExit, playing: false) == .card && L.next(.card, .cardTimeout, playing: false) == .idle, "card sticks until timeout")
        let t0 = Date()
        check(!L.cardShouldCollapse(shownAt: t0, now: t0 + 4.9, hovered: false) && L.cardShouldCollapse(shownAt: t0, now: t0 + 5, hovered: false)
              && !L.cardShouldCollapse(shownAt: t0, now: t0 + 9, hovered: true), "card auto-collapse 5 s unless hovered")
        // now playing math
        check(NowPlayingMath.position(base: 10, sampledAt: t0, now: t0 + 2.5, playing: true, duration: 100) == 12.5, "position extrapolates")
        check(NowPlayingMath.position(base: 10, sampledAt: t0, now: t0 + 5, playing: false, duration: 100) == 10, "paused position frozen")
        check(NowPlayingMath.position(base: 99, sampledAt: t0, now: t0 + 5, playing: true, duration: 100) == 100, "position clamps to duration")
        check(NowPlayingMath.durationSeconds(raw: 215000, source: .spotify) == 215 && NowPlayingMath.durationSeconds(raw: 215, source: .music) == 215, "Spotify ms vs Music s")
        check(CardView.label(.log, .water) == "I drank a glass" && CardView.label(.snooze, .eyes) == "Later", "card buttons use plain words")
        check(CardView.label(.start, .mac) == L10n.t("care.open"), "mac care button says Open in Finder")
    }
}
#endif
