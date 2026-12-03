import Foundation

struct City { let name: String; let lat: Double; let lon: Double; let tz: Double }  // tz: WIB 7, WITA 8, WIT 9

struct PrayerTimes: Equatable { var fajr, dhuhr, asr, maghrib, isha: Int }  // minute of day

enum Prayer {
    static let cities: [City] = [
        City(name: "Jakarta", lat: -6.2088, lon: 106.8456, tz: 7), City(name: "Surabaya", lat: -7.2575, lon: 112.7521, tz: 7),
        City(name: "Bandung", lat: -6.9175, lon: 107.6191, tz: 7), City(name: "Medan", lat: 3.5952, lon: 98.6722, tz: 7),
        City(name: "Semarang", lat: -6.9667, lon: 110.4167, tz: 7), City(name: "Palembang", lat: -2.9761, lon: 104.7754, tz: 7),
        City(name: "Yogyakarta", lat: -7.7956, lon: 110.3695, tz: 7), City(name: "Tangerang", lat: -6.1783, lon: 106.6319, tz: 7),
        City(name: "Depok", lat: -6.4025, lon: 106.7942, tz: 7), City(name: "Bekasi", lat: -6.2383, lon: 106.9756, tz: 7),
        City(name: "Bogor", lat: -6.5944, lon: 106.7892, tz: 7), City(name: "Malang", lat: -7.9666, lon: 112.6326, tz: 7),
        City(name: "Padang", lat: -0.9471, lon: 100.4172, tz: 7), City(name: "Pekanbaru", lat: 0.5071, lon: 101.4478, tz: 7),
        City(name: "Bandar Lampung", lat: -5.4500, lon: 105.2667, tz: 7), City(name: "Banda Aceh", lat: 5.5483, lon: 95.3238, tz: 7),
        City(name: "Pontianak", lat: -0.0263, lon: 109.3425, tz: 7), City(name: "Jambi", lat: -1.6101, lon: 103.6131, tz: 7),
        City(name: "Denpasar", lat: -8.6705, lon: 115.2126, tz: 8), City(name: "Makassar", lat: -5.1477, lon: 119.4327, tz: 8),
        City(name: "Balikpapan", lat: -1.2379, lon: 116.8529, tz: 8), City(name: "Banjarmasin", lat: -3.3194, lon: 114.5908, tz: 8),
        City(name: "Manado", lat: 1.4748, lon: 124.8421, tz: 8), City(name: "Samarinda", lat: -0.5022, lon: 117.1537, tz: 8),
        City(name: "Mataram", lat: -8.5833, lon: 116.1167, tz: 8), City(name: "Kupang", lat: -10.1772, lon: 123.607, tz: 8),
        City(name: "Palu", lat: -0.9003, lon: 119.8779, tz: 8), City(name: "Jayapura", lat: -2.5337, lon: 140.7181, tz: 9),
        City(name: "Ambon", lat: -3.6954, lon: 128.1814, tz: 9), City(name: "Sorong", lat: -0.8762, lon: 131.2558, tz: 9),
    ]
    static func city(_ name: String) -> City? { cities.first { $0.name == name } }

    private static func rad(_ d: Double) -> Double { d * .pi / 180 }
    private static func deg(_ r: Double) -> Double { r * 180 / .pi }
    private static func fix(_ x: Double, _ m: Double) -> Double { let r = x.truncatingRemainder(dividingBy: m); return r < 0 ? r + m : r }

    /// Kemenag: Fajr 20, Isha 18, Asr shadow x1, Maghrib at sunset (-0.833), +2 min ihtiyat, rounded up.
    static func times(year: Int, month: Int, day: Int, city c: City) -> PrayerTimes {
        var y = year, m = month
        if m <= 2 { y -= 1; m += 12 }
        let a = floor(Double(y) / 100), b = 2 - a + floor(a / 4)
        let jd0 = floor(365.25 * Double(y + 4716)) + floor(30.6001 * Double(m + 1)) + Double(day) + b - 1524.5
        let d = jd0 - c.lon / 360 - 2451545.0
        let g = fix(357.529 + 0.98560028 * d, 360), q = fix(280.459 + 0.98564736 * d, 360)
        let L = fix(q + 1.915 * sin(rad(g)) + 0.020 * sin(rad(2 * g)), 360)
        let e = 23.439 - 0.00000036 * d
        let ra = fix(deg(atan2(cos(rad(e)) * sin(rad(L)), cos(rad(L)))) / 15, 24)
        let eqt = q / 15 - ra
        let decl = asin(sin(rad(e)) * sin(rad(L)))
        let noon = 12 + c.tz - c.lon / 15 - eqt
        func t(_ angle: Double) -> Double {   // hours after solar noon at sun altitude -angle
            let v = (-sin(rad(angle)) - sin(decl) * sin(rad(c.lat))) / (cos(decl) * cos(rad(c.lat)))
            return deg(acos(max(-1, min(1, v)))) / 15
        }
        let asrAlt = deg(atan(1 / (1 + tan(abs(rad(c.lat) - decl)))))   // altitude where shadow = object + noon shadow
        let asrT = deg(acos(max(-1, min(1, (sin(rad(asrAlt)) - sin(decl) * sin(rad(c.lat))) / (cos(decl) * cos(rad(c.lat))))))) / 15
        func mins(_ h: Double) -> Int { Int(ceil(fix(h, 24) * 60 - 1e-9)) + 2 }
        return PrayerTimes(fajr: mins(noon - t(20)), dhuhr: mins(noon), asr: mins(noon + asrT),
                           maghrib: mins(noon + t(0.833)), isha: mins(noon + t(18)))
    }

    /// Next prayer name at/after minute-of-day, nil after Isha.
    static func next(_ p: PrayerTimes, after m: Int) -> (name: String, minute: Int)? {
        [("Subuh", p.fajr), ("Dzuhur", p.dhuhr), ("Ashar", p.asr), ("Maghrib", p.maghrib), ("Isya", p.isha)].first { $0.1 >= m }
    }
    static func card(name: String) -> Card {
        var c = Card.make(.prayer, id: "prayer-\(name)"); c.title = "Waktu \(name)"; c.subtitle = "Saatnya sholat \(name)"; return c
    }
}
