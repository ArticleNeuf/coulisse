import SwiftUI

@MainActor public protocol PlaybackProfile: Identifiable, Equatable {
    var server: String { get }
    var profileName: String { get }
}

/// L'ordre permet de changer de profil principal sur la télé. Dans les réglages, on le garde.
@MainActor struct ProfileSelection<Profile: PlaybackProfile> {
    private(set) var profiles: [Profile] = []

    init(current: Profile?, companions: [Profile]) {
        guard let current else { return }
        profiles = [current]
        for account in companions where allows(account) && !profiles.contains(account) {
            profiles.append(account)
        }
    }

    var lead: Profile? { profiles.first }
    var companions: [Profile] { Array(profiles.dropFirst()) }

    func allows(_ profile: Profile) -> Bool {
        lead == nil || lead?.server == profile.server
    }

    mutating func toggle(_ profile: Profile, keepingLead: Bool) {
        guard allows(profile), !keepingLead || profile != lead else { return }
        if let index = profiles.firstIndex(of: profile) {
            profiles.remove(at: index)
        } else {
            profiles.append(profile)
        }
    }
}

public enum ProfileActivity {
    case watch, listen

    var title: String { self == .watch ? "Qui regarde ?" : "Qui écoute ?" }
    var groupTitle: String { self == .watch ? "Qui regarde ensemble ?" : "Qui écoute ensemble ?" }
    var action: String { self == .watch ? "Regarder ensemble" : "Écouter ensemble" }
    var instructions: String {
        self == .watch
            ? "Chaque profil sélectionné garde sa progression et ses titres vus."
            : "Les prochains morceaux compteront dans les écoutes de chaque profil sélectionné."
    }
    var subtitle: String {
        self == .watch ? "Un profil, sa bibliothèque et ses demandes." : "Un compte, sa discothèque et ses écoutes."
    }
}

/// La page de choix sur Apple TV et sa carte dans les réglages sur iPhone, iPad et Mac.
/// L'app applique la sélection au lecteur et fournit la photo de chaque compte.
public struct ProfilePage<Profile: PlaybackProfile, Face: View>: View where Profile.ID == String {
    private let activity: ProfileActivity
    private let access: ProfileAccess
    private let accounts: [Profile]
    private let active: ProfileSelection<Profile>
    private let add: (() -> Void)?
    private let select: (Profile, [Profile]) -> Void
    private let face: (Profile, CGFloat) -> Face

    public init(_ activity: ProfileActivity, access: ProfileAccess, accounts: [Profile], current: Profile?, companions: [Profile],
                add: (() -> Void)? = nil, select: @escaping (Profile, [Profile]) -> Void,
                @ViewBuilder face: @escaping (Profile, CGFloat) -> Face) {
        self.activity = activity
        self.access = access
        self.accounts = accounts
        self.active = ProfileSelection(current: current, companions: companions)
        self.add = add
        self.select = select
        self.face = face
    }

    private var canGroup: Bool {
        accounts.contains { $0 != active.lead && !access.isChild($0.id) && active.allows($0) } && active.lead != nil
    }

    #if os(tvOS)
    @FocusState private var focused: Profile.ID?
    @State private var draft: ProfileSelection<Profile>?
    private var editing: Bool { draft != nil }
    private var selection: ProfileSelection<Profile> { draft ?? active }

    public var body: some View {
        ProfilePicker(editing ? activity.groupTitle : activity.title,
                      instructions: editing ? activity.instructions : nil) {
            bubbles(side: 180)
            if !editing && canGroup {
                Rectangle().fill(.white.opacity(0.2)).frame(width: 2, height: 180)
                Button {
                    draft = active
                    focused = active.lead?.id
                } label: {
                    ProfileBubble(name: "Ensemble", caption: "Plusieurs profils") {
                        ZStack {
                            Rectangle().fill(Color.echoButton)
                            Image(systemName: "person.2.fill").font(.system(size: 64, weight: .medium))
                                .foregroundStyle(Color.brandContent)
                        }
                    }
                }
                .buttonStyle(.bubble)
            }
        }
        .actions {
            if let draft {
                HStack(spacing: 30) {
                    Button("Annuler") { self.draft = nil }
                    Button(activity.action, systemImage: "person.2.fill") {
                        guard let lead = draft.lead, !draft.companions.isEmpty else { return }
                        self.draft = nil
                        select(lead, draft.companions)
                    }
                    .disabled(draft.profiles.count < 2)
                }
            }
        }
        .onAppear { focused = active.lead?.id }
        .onDisappear { draft = nil }
        .onChange(of: accounts) { draft = nil }
    }
    #else
    @State private var choosing = false
    private var editing: Bool { canGroup && (choosing || !active.companions.isEmpty) }
    private var selection: ProfileSelection<Profile> { active }

    public var body: some View {
        SettingsCard(activity.title, footer: editing ? activity.instructions : activity.subtitle) {
            ProfileStrip { side in
                bubbles(side: side)
                if let add {
                    Button(action: add) { ProfileBubble(name: "Ajouter", symbol: "plus", side: side) }
                        .buttonStyle(.plain).pointer()
                        .accessibilityLabel("Ajouter un compte")
                }
            }
            Divider().padding(.leading, 16)
            Toggle(isOn: Binding(get: { editing }, set: { enabled in
                choosing = enabled
                if !enabled, let lead = active.lead { select(lead, []) }
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(activity.action, systemImage: "person.2.fill")
                    if !canGroup {
                        Text("Ajoute un autre profil adulte du même serveur.").font(.caption).foregroundStyle(.secondary)
                    } else if editing && active.companions.isEmpty {
                        Text("Sélectionnez au moins un autre profil.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .toggleStyle(.switch)
            .clickDisabled(!canGroup)
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .onChange(of: active.lead) { choosing = false }
        .onChange(of: canGroup) { if !canGroup { choosing = false } }
    }
    #endif

    private func pick(_ profile: Profile) {
        guard editing else { return select(profile, []) }
        #if os(tvOS)
        draft?.toggle(profile, keepingLead: false)
        #else
        var group = active
        group.toggle(profile, keepingLead: true)
        choosing = true
        if let lead = group.lead { select(lead, group.companions) }
        #endif
    }

    private func caption(_ profile: Profile) -> String? {
        if editing && profile == selection.lead { return "Principal" }
        let host = accounts.contains { $0.server != profile.server } ? URL(string: profile.server)?.host : nil
        let text = [host, access.caption(profile.id)].compactMap { $0 }.joined(separator: " · ")
        return text.isEmpty ? nil : text
    }

    private func bubble(_ profile: Profile, side: CGFloat) -> some View {
        let selected = selection.profiles.contains(profile)
        return ProfileBubble(name: profile.profileName, caption: caption(profile), current: selected, side: side) {
            face(profile, side)
        }
        .overlay(alignment: .topTrailing) {
            if editing && !access.isChild(profile.id) && selection.allows(profile) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: side * 0.26))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(selected ? Color.brandContent : .white.opacity(0.8), Color.echoButton)
                    .background(Circle().fill(Color.base100).padding(2))
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(profile.profileName)
        .accessibilityValue(caption(profile) ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func bubbles(side: CGFloat) -> some View {
        ForEach(accounts) { profile in
            let incompatible = editing && (access.isChild(profile.id) || !selection.allows(profile))
            #if os(tvOS)
            Button { pick(profile) } label: { bubble(profile, side: side) }
                .buttonStyle(.bubble)
                .accessibilityLabel(profile.profileName)
                .focused($focused, equals: profile.id)
                .disabled(incompatible)
                .opacity(incompatible ? 0.4 : 1)
            #else
            if editing && profile == active.lead {
                bubble(profile, side: side)
            } else {
                Button { pick(profile) } label: { bubble(profile, side: side) }
                    .buttonStyle(.plain).pointer()
                    .accessibilityLabel(profile.profileName)
                    .clickDisabled(incompatible)
            }
            #endif
        }
    }
}
