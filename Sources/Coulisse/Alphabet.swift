import Observation
import SwiftUI
import Synchronization

// Le rangement par lettre et la réglette des longues listes, partagés par Platine et Projecteur.

/// Une lettre de la réglette et ce qu'elle contient.
public struct LetterSection<Item>: Identifiable {
    public let letter: String
    public let items: [Item]

    public var id: String { letter }

    public init(letter: String, items: [Item]) {
        self.letter = letter
        self.items = items
    }
}

extension LetterSection: Sendable where Item: Sendable {}

public enum Alphabet {
    /// Filtrer un index déjà trié. La recherche ne refait ni le regroupement ni le tri.
    public static func filtered<Item>(_ sections: [LetterSection<Item>], including matches: (Item) -> Bool) -> [LetterSection<Item>] {
        sections.compactMap { section in
            let items = section.items.filter(matches)
            return items.isEmpty ? nil : LetterSection(letter: section.letter, items: items)
        }
    }

    @concurrent public static func index<Item: Sendable>(_ items: [Item],
                                                         name: @Sendable (Item) -> String) async -> [LetterSection<Item>] {
        guard !Task.isCancelled else { return [] }
        return sections(items, name: name)
    }

    public static let letters = (65...90).map { String(UnicodeScalar($0)) } + ["#"]

    /// « Élodie » va sous E ; un titre qui commence par un chiffre ou un signe, sous #.
    public static func letter(of name: String) -> String {
        guard let first = name.first else { return "#" }
        if first.isASCII, let ascii = first.asciiValue {
            if ascii >= 65 && ascii <= 90 { return letters[Int(ascii - 65)] }
            if ascii >= 97 && ascii <= 122 { return letters[Int(ascii - 97)] }
            return "#"
        }
        let folded = String(first).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        if let scalar = folded.unicodeScalars.first {
            let value = scalar.value
            if value >= 65 && value <= 90 { return letters[Int(value - 65)] }
            if value >= 97 && value <= 122 { return letters[Int(value - 97)] }
        }
        return "#"
    }

    // ponytail: on charge et on trie tout côté app, le serveur ne dit pas où commence une lettre ;
    // à revoir au-delà de quelques dizaines de milliers de plages.
    public static func sections<Item>(_ items: [Item], name: (Item) -> String) -> [LetterSection<Item>] {
        var groups: [String: [(item: Item, key: String)]] = [:]
        groups.reserveCapacity(27)
        for item in items {
            let key = name(item)
            groups[letter(of: key), default: []].append((item, key))
        }
        return letters.compactMap { letter in
            guard var group = groups[letter] else { return nil }
            group.sort { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            return LetterSection(letter: letter, items: group.map(\.item))
        }
    }
}

/// Quelle lettre est en haut de l'écran : la première dont une ligne est visible.
@MainActor @Observable
public final class LetterTracker {
    public private(set) var current: String?
    @ObservationIgnored private var visible: [String: Set<String>] = [:]
    @ObservationIgnored nonisolated private let topBits = Atomic<UInt64>(0)
    /// Où finit ce qui cache le haut de la liste (la barre de titre), à l'écran.
    public var top: CGFloat {
        get { CGFloat(Double(bitPattern: topBits.load(ordering: .relaxed))) }
        set { topBits.store(Double(newValue).bitPattern, ordering: .relaxed) }
    }

    public init() {}

    nonisolated func isBelowTop(_ maxY: CGFloat) -> Bool {
        maxY > CGFloat(Double(bitPattern: topBits.load(ordering: .relaxed)))
    }

    public func row(_ id: String, letter: String, isVisible: Bool) {
        if isVisible {
            guard visible[letter, default: []].insert(id).inserted else { return }
        } else {
            guard visible[letter]?.remove(id) != nil else { return }
        }
        if let top = Alphabet.letters.first(where: { visible[$0]?.isEmpty == false }), top != current { current = top }
    }
}

public extension View {
    /// Une ligne compte tant qu'elle dépasse sous la barre de titre.
    func tracksLetter(_ letter: String, id: String, in tracker: LetterTracker) -> some View {
        // Ne réveille le fil principal qu'au franchissement du bord supérieur, jamais à chaque pixel de défilement.
        onGeometryChange(for: Bool.self) { tracker.isBelowTop($0.frame(in: .global).maxY) } action: {
            tracker.row(id, letter: letter, isVisible: $0)
        }
        .onDisappear { tracker.row(id, letter: letter, isVisible: false) }
    }

    /// Le haut de la liste, pour `tracksLetter`.
    func tracksListTop(in tracker: LetterTracker) -> some View {
        onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY + $0.safeAreaInsets.top } action: {
            tracker.top = $0
        }
    }
}

#if !os(tvOS)
/// La réglette : un doigt qui glisse dessus fait défiler, et la lettre en cours ressort.
public struct AlphabetRail: View {
    let available: [String]
    let tracker: LetterTracker
    let jump: (String) -> Void

    public init(available: [String], tracker: LetterTracker, jump: @escaping (String) -> Void) {
        self.available = available
        self.tracker = tracker
        self.jump = jump
    }

    @State private var scrubbed: String?

    public var body: some View {
        let availableSet = Set(available)
        GeometryReader { geometry in
            let height = min(16, geometry.size.height / CGFloat(Alphabet.letters.count))
            VStack(spacing: 0) {
                ForEach(Alphabet.letters, id: \.self) { letter in
                    let isCurrent = letter == tracker.current
                    Text(letter)
                        .font(.system(size: min(11, height * 0.75), weight: isCurrent ? .heavy : .semibold))
                        .foregroundStyle(isCurrent ? Color.brand : .white.opacity(availableSet.contains(letter) ? 0.55 : 0.18))
                        .scaleEffect(isCurrent ? 1.3 : 1)
                        .frame(width: 20, height: height)
                }
            }
            .contentShape(.rect)
            // Le doigt cache la réglette : la lettre visée s'affiche à côté.
            .overlay(alignment: .topLeading) {
                if let scrubbed, let index = Alphabet.letters.firstIndex(of: scrubbed) {
                    Text(scrubbed).font(.display(28, relativeTo: .title))
                        .frame(width: 56, height: 56)
                        .glassEffect(in: .circle)
                        .offset(x: -68, y: CGFloat(index) * height - 28)
                }
            }
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let index = min(max(Int(drag.location.y / height), 0), Alphabet.letters.count - 1)
                // Une lettre vide mène à la suivante qui existe, sinon à la dernière.
                let letter = Alphabet.letters[index...].first(where: available.contains) ?? available.last
                guard let letter, letter != scrubbed else { return }
                scrubbed = letter
                jump(letter)
            }.onEnded { _ in scrubbed = nil })
            .sensoryFeedback(.selection, trigger: scrubbed)
            .frame(maxHeight: .infinity)
        }
        .frame(width: 20)
        .padding(.trailing, 2)
        .accessibilityElement()
        .accessibilityLabel("Index alphabétique")
        .accessibilityValue(tracker.current ?? "")
        .accessibilityAdjustableAction { direction in
            let position = tracker.current.flatMap(available.firstIndex(of:)) ?? 0
            let target = direction == .increment ? position + 1 : position - 1
            if available.indices.contains(target) { jump(available[target]) }
        }
    }
}
#endif
