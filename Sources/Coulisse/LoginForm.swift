import SwiftUI

/// Le formulaire de connexion. L’illustration, le focus et la validation restent dans l’app.
public struct LoginForm<Fields: View, Footer: View>: View {
    private let title: String
    private let brand: EchoBrand?
    private let subtitle: String
    private let button: String
    private let busy: Bool
    private let canSubmit: Bool
    private let showsProgress: Bool
    private let error: String?
    private let submit: () -> Void
    private let fields: Fields
    private let footer: Footer

    public init(_ title: String, brand: EchoBrand? = nil, subtitle: String, button: String, busy: Bool, canSubmit: Bool = true,
                showsProgress: Bool = true,
                error: String?, submit: @escaping () -> Void, @ViewBuilder fields: () -> Fields,
                @ViewBuilder footer: () -> Footer = { EmptyView() }) {
        self.title = title
        self.brand = brand
        self.subtitle = subtitle
        self.button = button
        self.busy = busy
        self.canSubmit = canSubmit
        self.showsProgress = showsProgress
        self.error = error
        self.submit = submit
        self.fields = fields()
        self.footer = footer()
    }

    public var body: some View {
        VStack(spacing: 22) {
            VStack(spacing: 6) {
                if let brand {
                    EchoLoginTitle(brand)
                } else {
                    Text(title).font(.display(48, relativeTo: .largeTitle))
                }
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.bottom, 10)

            VStack(spacing: 0) { fields }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                #if !os(tvOS)
                .glassEffect(.regular, in: .rect(cornerRadius: 22))
                #endif

            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.yellow)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button(action: submit) {
                Group {
                    if busy && showsProgress {
                        ProgressView().tint(Color.brandContent)
                    } else {
                        Text(button).font(.headline)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 30)
            }
            .echoLoginButton()
            .controlSize(.large)
            .disabled(busy || !canSubmit)
            .pointer(loading: busy)
            .accessibilityLabel(button)

            footer
        }
        .padding(.horizontal, 24)
    }
}

/// Après une déconnexion hors ligne, les autres profils restent accessibles sans ressaisie.
public struct SavedProfileButton<Profile: PlaybackProfile>: View {
    private let profiles: [Profile]
    private let select: (Profile) -> Void
    @State private var choosing = false

    public init(_ profiles: [Profile], select: @escaping (Profile) -> Void) {
        self.profiles = profiles
        self.select = select
    }

    public var body: some View {
        Button("Utiliser un compte enregistré") {
            if profiles.count == 1, let only = profiles.first { select(only) }
            else { choosing = true }
        }
            .pointer()
            .confirmationDialog("Comptes enregistrés", isPresented: $choosing) {
                ForEach(profiles) { profile in
                    let server = URL(string: profile.server)?.host() ?? profile.server
                    Button("\(profile.profileName) · \(server)") { select(profile) }
                }
                Button("Annuler", role: .cancel) {}
            }
    }
}

/// Les champs du formulaire, terminés par le mot de passe.
public struct LoginField<Content: View>: View {
    public enum Kind: String {
        case server = "server.rack"
        case username = "person.fill"
        case password = "lock.fill"
    }

    private let kind: Kind
    private let content: Content

    public init(_ kind: Kind, @ViewBuilder content: () -> Content) {
        self.kind = kind
        self.content = content()
    }

    public var body: some View {
        HStack(spacing: 14) {
            Image(systemName: kind.rawValue).foregroundStyle(Color.echoGradient).frame(width: 22)
                .accessibilityHidden(true)
            switch kind {
            case .server:
                content.textContentType(.URL)
                    #if !os(tvOS)
                    .keyboardType(.URL)
                    #endif
            case .username:
                content.textContentType(.username)
            case .password:
                content.textContentType(.password)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        #if !os(tvOS)
        if kind != .password {
            Rectangle().fill(.white.opacity(0.08)).frame(height: 0.5).padding(.leading, 54)
        }
        #endif
    }
}
