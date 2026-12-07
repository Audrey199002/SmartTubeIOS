import Foundation

// MARK: - Családi változat: nyelvi szűrő
//
// Cél: a magyar videók kerüljenek előre, az angolok maradhatnak, minden más nyelvű
// (különösen a nem latin betűs, pl. thai) videó maradjon ki.
//
// Egyetlen helyen fut: `VideoGroup.init` szűri a listákat, a keresés és a kezdőlap
// pedig `LanguageFilter.rank` szerint rendez. Az üzemmódot az app a beállításokból
// állítja be indításkor és változáskor (`LanguageFilter.mode`).

public enum LanguageFilterMode: String, Codable, CaseIterable, Sendable {
    /// Nincs szűrés (az eredeti működés).
    case off
    /// Magyar előre, angol is maradhat, a többi nyelv kimarad.
    case hungarianFirst
    /// Csak a magyarnak felismert és a bizonytalan latin betűs videók maradnak.
    case hungarianOnly
}

public enum ContentLanguage: Int, Comparable, Sendable {
    case hungarian = 0
    case english = 1
    case unknownLatin = 2
    case foreign = 3

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

public enum LanguageFilter {

    // MARK: Üzemmód (szálbiztos, a beállításokból töltődik)

    private final class Box: @unchecked Sendable {
        let lock = NSLock()
        var mode: LanguageFilterMode = .hungarianFirst
    }
    private static let box = Box()

    public static var mode: LanguageFilterMode {
        get { box.lock.lock(); defer { box.lock.unlock() }; return box.mode }
        set { box.lock.lock(); box.mode = newValue; box.lock.unlock() }
    }

    // MARK: Szólisták

    private static let hungarianWords: Set<String> = [
        "a", "az", "és", "egy", "is", "nem", "meg", "magyar", "magyarul", "mese", "mesék", "mesek",
        "rajzfilm", "rajzfilmek", "teljes", "rész", "resz", "szinkron", "szinkronnal", "szinkronos",
        "gyerekeknek", "gyerek", "gyermek", "dal", "dalok", "évad", "epizód", "epizod", "kacsa", "egér",
        "kis", "nagy", "film", "filmek", "mesefilm", "mesefilmek", "ovis", "óvodás", "tanulás", "színek",
        "állatok", "autók", "vonat", "játék", "játékok", "hogyan", "mit", "miért", "vagy", "van",
    ]

    private static let englishWords: Set<String> = [
        "the", "and", "of", "to", "in", "for", "with", "is", "on", "episode", "episodes", "full", "cartoon",
        "cartoons", "kids", "song", "songs", "official", "movie", "compilation", "season", "english",
        "classic", "classics", "story", "stories", "nursery", "rhymes", "learn", "learning", "toys", "toy",
        "how", "what", "best", "new", "funny", "baby", "colors", "animals", "cars", "train", "trains",
    ]

    /// Más nyelvekre jellemző szavak (spanyol, portugál, német, francia, olasz, lengyel, román,
    /// török, indonéz, holland, skandináv, cseh/szlovák stb.) és nyelvnevek.
    private static let otherWords: Set<String> = [
        "el", "la", "los", "las", "y", "del", "en", "con", "para", "por", "que", "español", "espanol",
        "latino", "castellano", "capitulo", "capítulo", "dibujos", "animados", "der", "die", "das", "und",
        "mit", "für", "fur", "auf", "deutsch", "folge", "ganze", "le", "les", "des", "et", "du", "une",
        "français", "francais", "dessin", "dessins", "animé", "anime", "os", "um", "uma", "português",
        "portugues", "dublado", "desenho", "desenhos", "il", "gli", "della", "italiano", "cartoni", "animati",
        "episodio", "polsku", "bajki", "bajka", "dla", "dzieci", "și", "în", "română", "romana", "desene",
        "animate", "ve", "bir", "türkçe", "turkce", "çizgi", "cizgi", "yang", "indonesia", "bahasa", "tagalog",
        "thai", "hindi", "urdu", "arabic", "russian", "vietsub", "pinoy", "nederlands", "svenska", "norsk",
        "dansk", "suomi", "česky", "cesky", "slovensky", "pohádka", "pohadka", "rozprávka", "dubbing",
    ]

    /// Más nyelvekre jellemző betűk (a magyar ékezeteken kívül).
    private static let otherLetters: Set<Character> = Set(
        "ñ¿¡çãõßłżśćńęąșțăîâğşıčřžšěůåøæäàèìòùêûôœëïÿđơưạảấầẩẫậắằẳẵặẹẻẽếềểễệỉịọỏốồổỗộớờởỡợụủứừửữựỳỵỷỹ"
    )

    // MARK: Felismerés

    /// Van-e a szövegben nem latin betű (thai, cirill, kínai, arab, héber, görög, indiai írások…).
    public static func hasForeignScript(_ text: String) -> Bool {
        for s in text.unicodeScalars where s.properties.isAlphabetic {
            let v = s.value
            let latin =
                (0x41...0x5A).contains(v) || (0x61...0x7A).contains(v)
                || (0xC0...0x24F).contains(v) || (0x1E00...0x1EFF).contains(v)
                || (0x2C60...0x2C7F).contains(v) || (0xA720...0xA7FF).contains(v)
                || v == 0xAA || v == 0xBA
            if !latin { return true }
        }
        return false
    }

    public static func classify(title: String, channel: String = "", description: String? = nil) -> ContentLanguage {
        let all = [title, channel, description ?? ""].joined(separator: " ")
        if hasForeignScript(all) { return .foreign }

        let text = (title + " " + (description ?? "").prefix(200)).lowercased()
        var hu = 0
        var en = 0
        var other = 0
        other += 2 * min(3, text.filter { otherLetters.contains($0) }.count)
        if text.contains("ő") || text.contains("ű") { hu += 2 }
        let words = text.split { !($0.isLetter || $0 == "'") }.map(String.init)
        for w in words {
            if hungarianWords.contains(w) { hu += 1 }
            if englishWords.contains(w) { en += 1 }
            if otherWords.contains(w) { other += 1 }
        }
        if other > hu + en { return .foreign }
        if hu > 0 && hu >= en { return .hungarian }
        if en > 0 { return .english }
        return .unknownLatin
    }

    public static func classify(_ v: Video) -> ContentLanguage {
        classify(title: v.title, channel: v.channelTitle, description: v.description)
    }

    // MARK: Alkalmazás

    /// Kiszűri a nem kívánt nyelvű videókat az aktuális üzemmód szerint (a sorrend marad).
    public static func filter(_ videos: [Video]) -> [Video] {
        switch mode {
        case .off:
            return videos
        case .hungarianFirst:
            return videos.filter { classify($0) != .foreign }
        case .hungarianOnly:
            return videos.filter {
                let c = classify($0)
                return c == .hungarian || c == .unknownLatin
            }
        }
    }

    /// Szűr, majd a magyar videókat előre veszi (stabil: azonos nyelven belül marad a YouTube sorrendje).
    /// Csak kereséshez és a kezdőlaphoz; az előzmények és a lejátszási listák sorrendje nem változik.
    public static func rank(_ videos: [Video]) -> [Video] {
        let kept = filter(videos)
        guard mode != .off else { return kept }
        return kept.enumerated()
            .sorted { a, b in
                let ca = classify(a.element) == .hungarian ? 0 : 1
                let cb = classify(b.element) == .hungarian ? 0 : 1
                return ca != cb ? ca < cb : a.offset < b.offset
            }
            .map(\.element)
    }
}
