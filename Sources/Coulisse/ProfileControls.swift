import SwiftUI

/// Cette carte configure uniquement le profil ouvert, jamais celui d’un autre utilisateur.
public struct ProfileControls: View {
    private let access: ProfileAccess
    private let id: String
    private let name: String
    private let multiple: Bool
    private let lock: () -> Void
    private let changed: () -> Void
    @State private var gate = ProfileGate()
    @State private var confirming = false
    @State private var error: String?

    public init(access: ProfileAccess, id: String, name: String, multiple: Bool,
                lock: @escaping () -> Void, changed: @escaping () -> Void) {
        self.access = access
        self.id = id
        self.name = name
        self.multiple = multiple
        self.lock = lock
        self.changed = changed
    }

    private var child: Bool { access.isChild(id) }

    public var body: some View {
        SettingsCard("Accès à \(name)", footer: explanation) {
            VStack(alignment: .leading, spacing: 12) {
                if multiple {
                    Toggle(isOn: Binding(get: { access.defaultID == id },
                                         set: { access.prefer($0 ? id : nil) })) {
                        Label("Profil par défaut", systemImage: "star")
                    }
                    .accessibilityIdentifier("profile.default")
                    Divider()
                }
                if access.hasPIN(id) {
                    action("Modifier le code PIN", "key") {
                        gate.changePIN(access, id: id, name: name)
                    }
                    action("Retirer le code PIN", "lock.open") {
                        gate.changePIN(access, id: id, name: name, remove: true)
                    }
                } else {
                    action("Créer un code PIN", "lock") {
                        gate.changePIN(access, id: id, name: name)
                    }
                }
                if !child && access.needsPIN(id) { action("Verrouiller maintenant", "lock.fill", lock) }
                Divider()
                if access.hasChildren {
                    action("Modifier le code parental", "person.badge.key") {
                        gate.changeParentPIN(access)
                    }
                }
                action(child ? "Désactiver le mode enfant" : "Activer le mode enfant", "figure.and.child.holdinghands") {
                    confirming = true
                }
                if let error { Text(error).font(.footnote).foregroundStyle(.yellow) }
            }
            .padding(18)
        }
        .profilePrompts(gate)
        .alert(child ? "Quitter le mode enfant ?" : "Utiliser \(name) comme profil enfant ?", isPresented: $confirming) {
            Button("Annuler", role: .cancel) {}
            Button("Continuer") {
                if child {
                    do {
                        try access.setChild(false, for: id)
                        changed()
                    } catch { self.error = error.localizedDescription }
                } else {
                    gate.enableChild(access, id: id, changed: changed)
                }
            }
        } message: {
            Text(child ? "Ce profil retrouvera l’interface complète. Les restrictions du serveur resteront inchangées."
                 : "Configure d’abord les restrictions de ce compte sur le serveur. L’app limite la navigation à sa bibliothèque. Le code parental protège les réglages et les profils adultes sans PIN personnel sur cet appareil.")
        }
    }

    private var explanation: String {
        var lines: [String] = []
        if multiple {
            if access.defaultID == id {
                lines.append(access.needsPIN(id) ? "Au démarrage, saisis directement le code de ce profil."
                             : "Ce profil s’ouvre au démarrage.")
            } else {
                lines.append("Active cette option pour ouvrir ce profil au démarrage.")
            }
        }
        if access.hasChildren {
            lines.append("Les profils adultes sans PIN personnel utilisent le code parental.")
        }
        lines.append("Le mode enfant utilise les restrictions du serveur. Ces réglages restent sur cet appareil.")
        return lines.joined(separator: " ")
    }

    private func action(_ title: String, _ symbol: String, _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Label(title, systemImage: symbol)
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                .contentShape(.rect)
        }
        #if !os(tvOS)
        .buttonStyle(.plain).pointer()
        #endif
    }
}

/// La bibliothèque enfant ne contient ni lien vers les réglages complets, ni accès au catalogue externe.
public struct ChildSpace<Content: View>: View {
    let access: ProfileAccess
    let id: String
    let name: String
    let multiple: Bool
    let switchProfile: () -> Void
    let changed: () -> Void
    let content: (@escaping () -> Void, @escaping () -> Void) -> Content
    @State private var showParent = false

    public init(access: ProfileAccess, id: String, name: String, multiple: Bool,
                switchProfile: @escaping () -> Void, changed: @escaping () -> Void,
                @ViewBuilder content: @escaping (@escaping () -> Void, @escaping () -> Void) -> Content) {
        self.access = access
        self.id = id
        self.name = name
        self.multiple = multiple
        self.switchProfile = switchProfile
        self.changed = changed
        self.content = content
    }

    public var body: some View {
        content(switchProfile, { showParent = true })
            #if os(tvOS)
            .fullScreenCover(isPresented: $showParent) { parents }
            #else
            .sheet(isPresented: $showParent) { parents }
            #endif
    }

    private var parents: some View {
        ParentPanel(access: access, close: { showParent = false }) {
            ProfileControls(access: access, id: id, name: name, multiple: multiple, lock: switchProfile, changed: changed)
        }
    }
}

private struct ParentPanel<Panel: View>: View {
    let access: ProfileAccess
    let close: () -> Void
    @ViewBuilder let content: Panel
    @State private var unlocked = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if unlocked {
                NavigationStack {
                    SettingsPage("Espace parents") {
                        content
                        Button("Terminé", action: close)
                    }
                }
            } else {
                ProfileUnlock(prompt: .init(access: access, checks: [ProfileGate.parent], apply: { unlocked = true }),
                              dismissOnSuccess: false, close: close)
            }
        }
        .onChange(of: phase) { _, value in if value == .background { close() } }
        .preferredColorScheme(.dark)
    }
}
