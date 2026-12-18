import SwiftUI

public extension View {
    @ViewBuilder func profilePrompts(_ gate: ProfileGate) -> some View {
        @Bindable var gate = gate
        #if os(tvOS)
        fullScreenCover(item: $gate.prompt) { entry in
            ProfileUnlock(prompt: entry) { gate.prompt = nil }
        }
        #else
        sheet(item: $gate.prompt) { entry in
            ProfileUnlock(prompt: entry) { gate.prompt = nil }
        }
        #endif
    }
}

struct ProfileUnlock: View {
    let prompt: ProfileGate.Prompt
    var dismissOnSuccess = true
    let close: () -> Void
    @State private var code = ""
    @State private var first: String?
    @State private var index = 0
    @State private var message: String?
    @State private var working = false
    @State private var task: Task<Void, Never>?
    @FocusState private var focused: Bool

    private var title: String {
        if index < prompt.checks.count { return prompt.checks[index].title }
        return first == nil ? (prompt.create?.title ?? "Code PIN") : "Confirmer le code"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Image(systemName: "lock.fill")
                    .font(.largeTitle).foregroundStyle(Color.echoButton)
                Text(title).font(.title2.bold()).multilineTextAlignment(.center)
                Text(first == nil ? "Saisis les 4 chiffres du code." : "Saisis le même code une seconde fois.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                SecureField("Code à 4 chiffres", text: $code)
                    .accessibilityLabel("Code PIN")
                    .accessibilityIdentifier("profile.pin")
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.title2.monospacedDigit())
                    .focused($focused)
                    .onChange(of: code) { _, value in
                        code = String(value.filter { $0.isASCII && $0.isNumber }.prefix(4))
                    }
                    .onSubmit(confirm)
                    #if !os(tvOS)
                    .padding(14).background(.white.opacity(0.1), in: .rect(cornerRadius: 16))
                    #endif
                if let message {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.yellow)
                        .accessibilityIdentifier("profile.pin.error")
                }
                Button(action: confirm) {
                    if working { ProgressView() } else { Text("Valider").frame(maxWidth: .infinity) }
                }
                .echoLoginButton()
                .accessibilityIdentifier("profile.pin.confirm")
                .disabled(code.count != 4 || working)
                Button("Annuler", action: close).disabled(working)
            }
            .padding(28)
            .frame(maxWidth: Screen.isWide ? 580 : 390)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .interactiveDismissDisabled(working)
        .background { EchoBackdrop().ignoresSafeArea() }
        .preferredColorScheme(.dark)
        .onAppear { focused = true }
        .onDisappear { task?.cancel(); code = ""; first = nil }
    }

    private func confirm() {
        guard code.count == 4, !working else { return }
        let input = code
        working = true
        code = ""
        message = nil
        task = Task { @MainActor in
            defer { working = false }
            do {
                let pin = prompt.access.pin
                if index < prompt.checks.count {
                    guard try await pin.verify(input, for: prompt.checks[index].key) else {
                        message = "Code incorrect. Réessaie."
                        focused = true
                        return
                    }
                    index += 1
                    if index < prompt.checks.count || prompt.create != nil { focused = true; return }
                } else if let create = prompt.create {
                    guard let first else { self.first = input; focused = true; return }
                    guard first == input else {
                        self.first = nil
                        message = "Les codes ne correspondent pas. Recommence."
                        focused = true
                        return
                    }
                    try await pin.set(input, for: create.key)
                }
                try Task.checkCancellation()
                try prompt.apply()
                if dismissOnSuccess { close() }
            } catch is CancellationError {
            } catch {
                index = 0
                first = nil
                message = error.localizedDescription
                focused = true
            }
        }
    }
}

/// Point d’entrée affiché avant toute création de client authentifié.
public struct ProfileStart<Profile: PlaybackProfile, Face: View>: View where Profile.ID == String {
    let activity: ProfileActivity
    let access: ProfileAccess
    let accounts: [Profile]
    let preferred: String?
    let select: (Profile, ProfileGate) -> Void
    let login: () -> Void
    let face: (Profile, CGFloat) -> Face
    @State private var gate = ProfileGate()
    @State private var showAll = false
    @State private var started = false

    public init(_ activity: ProfileActivity, access: ProfileAccess, accounts: [Profile], preferred: String?,
                select: @escaping (Profile, ProfileGate) -> Void, login: @escaping () -> Void,
                @ViewBuilder face: @escaping (Profile, CGFloat) -> Face) {
        self.activity = activity
        self.access = access
        self.accounts = accounts
        self.preferred = preferred
        self.select = select
        self.login = login
        self.face = face
    }

    private var automatic: Profile? {
        showAll ? nil : accounts.first { $0.id == preferred }
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: Screen.isWide ? 44 : 26) {
                EchoWordmark(activity == .watch ? .projecteur : .platine, size: Screen.isWide ? 36 : 24)
                if let automatic {
                    Text(automatic.profileName).font(.largeTitle.bold()).multilineTextAlignment(.center)
                    Button("Déverrouiller", systemImage: "lock.fill") { select(automatic, gate) }
                        .echoLoginButton()
                    if accounts.count > 1 {
                        Button("Choisir un autre profil") { showAll = true }
                    }
                } else {
                    Text(activity.title).font(.display(34, relativeTo: .largeTitle))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: Screen.isWide ? 226 : 132), spacing: 16)],
                              spacing: Screen.isWide ? 50 : 26) {
                        ForEach(accounts) { profile in
                            let side: CGFloat = Screen.isWide ? 172 : 94
                            let host = Set(accounts.map(\.server)).count > 1 ? URL(string: profile.server)?.host : nil
                            let caption = [host, access.caption(profile.id)].compactMap { $0 }.joined(separator: " · ")
                            Button { select(profile, gate) } label: {
                                ProfileBubble(name: profile.profileName, caption: caption.isEmpty ? nil : caption, side: side) {
                                    face(profile, side)
                                }
                            }
                            .buttonStyle(.bubble)
                            .accessibilityLabel(profile.profileName)
                            .accessibilityValue(caption)
                        }
                    }
                    .frame(maxWidth: CGFloat(min(4, accounts.count)) * (Screen.isWide ? 254 : 152))
                }
                Button("Se connecter à un autre compte", systemImage: "person.badge.plus") {
                    gate.authorize(access, parent: true, perform: login)
                }
                .pointer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, Screen.isWide ? 66 : 30)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .background { EchoBackdrop(login: true).ignoresSafeArea() }
        .profilePrompts(gate)
        .onAppear {
            guard !started, let automatic else { return }
            started = true
            select(automatic, gate)
        }
    }
}
