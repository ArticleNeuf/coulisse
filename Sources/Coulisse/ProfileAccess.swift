import Foundation
import Observation

/// Préférences locales à l’application. La clé du compte contient aussi son serveur.
@MainActor @Observable
public final class ProfileAccess {
    private let defaults: UserDefaults
    let pin: ProfilePIN
    static let parentKey = "family.parent.pin"
    private var version = 0
    public private(set) var defaultID: String?
    public private(set) var children: Set<String>

    public init(defaults: UserDefaults = .standard, pin: ProfilePIN = ProfilePIN()) {
        self.defaults = defaults
        self.pin = pin
        defaultID = defaults.string(forKey: "profiles.preferred")
        children = Set(defaults.stringArray(forKey: "profiles.children") ?? [])
    }

    public func prefer(_ id: String?) {
        defaultID = id
        defaults.set(id, forKey: "profiles.preferred")
    }

    /// Ne jamais restaurer implicitement le dernier adulte dans une famille.
    public func preferred(among ids: [String]) -> String? {
        if let defaultID, !ids.contains(defaultID) { prefer(nil) }
        return ids.count == 1 ? ids.first : defaultID
    }

    public func isChild(_ id: String) -> Bool { children.contains(id) }

    public func hasPIN(_ id: String) -> Bool {
        _ = version
        return pin.isProtected(id)
    }

    public var hasChildren: Bool { !children.isEmpty }

    public func needsPIN(_ id: String) -> Bool {
        entryKey(id) != nil
    }

    func entryKey(_ id: String) -> String? {
        if hasPIN(id) { return id }
        return hasChildren && !isChild(id) ? Self.parentKey : nil
    }

    public func caption(_ id: String) -> String? {
        let parts = [isChild(id) ? "Enfant" : nil, needsPIN(id) ? "PIN" : nil,
                     defaultID == id ? "Par défaut" : nil].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    func changedPIN() { version += 1 }

    func setChild(_ child: Bool, for id: String) throws {
        if child {
            guard hasPIN(Self.parentKey) else { throw PINError.unavailable }
            children.insert(id)
        } else {
            if children == [id] { try pin.remove(Self.parentKey) }
            children.remove(id)
        }
        defaults.set(Array(children), forKey: "profiles.children")
    }

    public func forget(_ id: String) {
        if defaultID == id { prefer(nil) }
        // Un échec du trousseau conserve le verrou, même en cas de reconnexion.
        if isChild(id) { try? setChild(false, for: id) }
        if hasPIN(id) { try? pin.remove(id) }
        changedPIN()
    }
}

/// Une demande appartient à la vue qui l’a initiée, y compris dans une feuille de réglages.
/// Aucun déverrouillage réutilisable n’est conservé après l’action.
@MainActor @Observable
public final class ProfileGate {
    struct Step {
        let key: String
        let title: String
    }
    struct Prompt: Identifiable {
        let id = UUID()
        let access: ProfileAccess
        let checks: [Step]
        var create: Step?
        var apply: () throws -> Void
    }

    var prompt: Prompt?
    public init() {}

    public func authorize(_ access: ProfileAccess, profiles: [(String, String)] = [],
                          parent: Bool = false, perform: @escaping () -> Void) {
        var checks: [Step] = []
        if parent && access.hasChildren { checks.append(Self.parent) }
        for (id, name) in profiles {
            guard let key = access.entryKey(id), !checks.contains(where: { $0.key == key }) else { continue }
            checks.append(key == ProfileAccess.parentKey ? Self.parent : Step(key: key, title: "Code PIN de \(name)"))
        }
        if checks.isEmpty { perform(); return }
        prompt = Prompt(access: access, checks: checks, apply: perform)
    }

    /// Les enfants gardent toujours leur propre bibliothèque. Chaque nouveau participant
    /// d’une séance commune doit déverrouiller son profil avant la création de son client.
    public func select<P: PlaybackProfile>(_ account: P, companions: [P], among accounts: [P],
                                           current: P?, active: [P], access: ProfileAccess,
                                           apply: @escaping ([P]) -> Void) where P.ID == String {
        guard accounts.contains(account) else { return }
        let group = companions.filter {
            $0.server == account.server && $0 != account && accounts.contains($0)
                && !access.isChild(account.id) && !access.isChild($0.id)
        }
        let checks = ([account] + group).filter {
            $0 != current && ($0 == account || !active.contains($0))
        }
        authorize(access, profiles: checks.map { ($0.id, $0.profileName) }) { apply(group) }
    }

    static var parent: Step { Step(key: ProfileAccess.parentKey, title: "Code parental") }

    func changePIN(_ access: ProfileAccess, id: String, name: String, remove: Bool = false) {
        let personal = Step(key: id, title: "Code PIN de \(name)")
        let check = access.hasPIN(id) ? [personal] : []
        let create = Step(key: id, title: "Nouveau code PIN de \(name)")
        prompt = Prompt(access: access, checks: check, create: remove ? nil : create) {
            if remove { try access.pin.remove(id) }
            access.changedPIN()
        }
    }

    func changeParentPIN(_ access: ProfileAccess) {
        prompt = Prompt(access: access, checks: [Self.parent],
                        create: Step(key: ProfileAccess.parentKey, title: "Nouveau code parental")) {
            access.changedPIN()
        }
    }

    func enableChild(_ access: ProfileAccess, id: String, changed: @escaping () -> Void) {
        let existing = access.hasChildren || access.hasPIN(ProfileAccess.parentKey)
        prompt = Prompt(access: access, checks: existing ? [Self.parent] : [],
                        create: existing ? nil : Step(key: ProfileAccess.parentKey, title: "Créer le code parental")) {
            try access.setChild(true, for: id)
            changed()
        }
    }
}
