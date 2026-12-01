import AppKit
import SocleBarreDeMenus
import SwiftUI
import UniformTypeIdentifiers

/// Fenêtre de réglages (⌘,) : tout ce que le menu de la barre propose, rangé par onglets, et l'écran « À propos ».
/// Les valeurs vivent dans UserDefaults, sous les mêmes clés que les contrôleurs.
@MainActor
final class FenetreReglages {
    private var fenetre: NSWindow?
    private let garde: ControleurGarde

    init(garde: ControleurGarde) { self.garde = garde }

    func montrer(onglet: Onglet = .general) {
        if fenetre == nil {
            let f = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
                             styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            f.title = "Réglages de Hoverguard"
            f.isReleasedWhenClosed = false
            f.center()
            fenetre = f
        }
        fenetre?.contentView = NSHostingView(rootView: VueReglages(garde: garde, onglet: onglet))
        NSApp.activate()
        fenetre?.makeKeyAndOrderFront(nil)
        // Choisi depuis une autre app (Valance réaffiche notre menu et le presse par l'accessibilité) : macOS refuse
        // alors l'activation et la fenêtre s'ouvrait derrière. Elle passe devant quoi qu'il arrive.
        fenetre?.orderFrontRegardless()
    }

    enum Onglet: Hashable, CaseIterable, Identifiable {
        case general, agents, alertes, eveil, aPropos
        var id: Self { self }
        var titre: String {
            switch self {
            case .general: "Garde"
            case .agents: "Agents"
            case .alertes: "Alertes"
            case .eveil: "Éveil"
            case .aPropos: "À propos"
            }
        }
        var icone: String {
            switch self {
            case .general: "lock.shield"
            case .agents: "person.3"
            case .alertes: "bell.badge"
            case .eveil: "bolt"
            case .aPropos: "info.circle"
            }
        }
    }
}

private struct VueReglages: View {
    let garde: ControleurGarde
    @State var onglet: FenetreReglages.Onglet?

    init(garde: ControleurGarde, onglet: FenetreReglages.Onglet) {
        self.garde = garde
        _onglet = State(initialValue: onglet)
    }

    // Barre latérale, comme Réglages Système : cinq rubriques tiennent sans menu de débordement.
    var body: some View {
        NavigationSplitView {
            List(FenetreReglages.Onglet.allCases, selection: $onglet) { o in
                Label(o.titre, systemImage: o.icone).tag(o)
            }
            .navigationSplitViewColumnWidth(170)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Group {
                switch onglet ?? .general {
                case .general: General(garde: garde)
                case .agents: Agents(garde: garde)
                case .alertes: Alertes()
                case .eveil: Eveil()
                case .aPropos: APropos()
                }
            }
            .navigationTitle((onglet ?? .general).titre)
        }
        .frame(width: 760, height: 520)
    }
}

private struct General: View {
    @AppStorage("phrase") private var phrase = ""
    @AppStorage("gardeAutoMinutes") private var gardeAuto = 15
    @AppStorage("gardeAutoSansAgent") private var gardeAutoSansAgent = true
    @AppStorage("capotFerme") private var capotFerme = false
    @AppStorage("rapportAuRetour") private var rapportAuRetour = false
    @AppStorage("intensiteLasers") private var lasers = 0.35
    @AppStorage("styleVoile") private var style = StyleVoile.drone.rawValue
    @AppStorage("imageVoile") private var imageVoile = ""
    var garde: ControleurGarde?
    @State private var connexion = OuvertureALaConnexion.active

    var body: some View {
        Form {
            Section("Poser la garde") {
                LabeledContent("Raccourci", value: "⌃⌘W")
                Picker("Toute seule après", selection: $gardeAuto) {
                    Text("Jamais").tag(0)
                    ForEach([5, 10, 15, 30], id: \.self) { Text("\($0) min sans activité").tag($0) }
                }
                Toggle("Même si aucun agent ne travaille", isOn: $gardeAutoSansAgent).disabled(gardeAuto == 0)
                Text(gardeAutoSansAgent ? "Comme un économiseur d'écran : le Mac se garde dès que vous le laissez." : "Seulement si des agents travaillent.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Capot fermé") {
                Toggle("Capot fermé sous la garde : rester éveillé", isOn: Binding(
                    get: { capotFerme },
                    set: { actif in
                        // La veille capot fermé ne s'interdit qu'en administrateur : une seule fois, mot de passe
                        // tapé dans la fenêtre de macOS.
                        if actif, !VeilleCapot.autorisee, !VeilleCapot.autoriser() { return }
                        capotFerme = actif
                        // Option décochée : la règle sudo ne reste pas sur le Mac (mot de passe administrateur ;
                        // en cas de refus l'option reste décochée et la règle peut se retirer à la main, SECURITY.md).
                        if !actif, VeilleCapot.autorisee { _ = VeilleCapot.retirer() }
                    }))
                Text("Garde posée, fermer l'écran ne change rien : le Mac reste éveillé, les agents continuent, la garde reste. Sans la garde, fermer l'écran verrouille la session et le Mac dort comme d'habitude (sauf avec un écran externe). La veille n'est interdite que sous la garde, et plus sous le seuil de batterie de l'éveil. Capot fermé, l'écran intégré est éteint : les agents qui lisent les pages continuent, ceux qui regardent l'écran par captures ne voient rien sans écran externe. Attention à la chaleur dans un sac.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Au retour") {
                Toggle("Ouvrir le rapport de la garde au déverrouillage", isOn: $rapportAuRetour)
                Text("Sinon, il reste disponible dans le menu : « Rapport de la dernière garde… ».")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Voile") {
                Picker("Style", selection: $style) {
                    ForEach(StyleVoile.allCases) { Text($0.titre).tag($0.rawValue) }
                }
                if style == StyleVoile.image.rawValue {
                    let images = ImagesVoile.lister(imageVoile)
                    LabeledContent("Photo, vidéo ou dossier") {
                        HStack {
                            Text(imageVoile.isEmpty ? "Aucun" : URL(fileURLWithPath: imageVoile).lastPathComponent)
                                .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            Button("Choisir…") { choisirImage() }
                        }
                    }
                    Text(images.isEmpty ? "Choisissez une photo, une vidéo (MP4, MOV) ou un dossier : tout défile, un élément toutes les 30 secondes. Les vidéos tournent en boucle, sans le son. Sans fichier lisible, le drone garde le voile."
                                        : images.count == 1 ? "Un seul élément, à l'écran pendant toute la garde." : "\(images.count) éléments, un toutes les 30 secondes.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if style != StyleVoile.drone.rawValue {
                    // Aperçu en direct (le drone, lui, se voit à la première garde).
                    let images = ImagesVoile.pour(style: style, choix: imageVoile)
                    FondVoile(style: StyleVoile.effectif(style, images: images.count), images: images)
                        .id(style + imageVoile)
                        .aspectRatio(16 / 10, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .clipShape(.rect(cornerRadius: 10))
                }
                TextField("Phrase affichée", text: $phrase, prompt: Text("Vide = une phrase drôle au hasard"))
            }
            if style == StyleVoile.drone.rawValue {
            Section("Lasers du drone") {
                Picker("Luminosité", selection: $lasers) {
                    Text("Éteints").tag(0.0)
                    Text("Doux").tag(0.35)
                    Text("Normaux").tag(0.7)
                    Text("Vifs").tag(1.0)
                }
                .pickerStyle(.segmented)
                .onChange(of: lasers) { garde?.intensiteLasers = $1 }
            }
            }
            Section("Lever la garde") {
                Text("Posez le doigt sur Touch ID, ou appuyez sur une touche puis tapez le mot de passe de la session. Échap renvoie le drone surveiller.")
                    .foregroundStyle(.secondary)
            }
            MisesAJour()
            Toggle("Ouvrir Hoverguard à la connexion", isOn: $connexion)
                .onChange(of: connexion) { if $1 != OuvertureALaConnexion.active { OuvertureALaConnexion.basculer() } }
        }
        .formStyle(.grouped)
    }

    /// Une image ou un dossier, choisi par l'utilisateur ; seul le chemin est gardé.
    private func choisirImage() {
        let panneau = NSOpenPanel()
        panneau.canChooseFiles = true
        panneau.canChooseDirectories = true
        panneau.allowsMultipleSelection = false
        panneau.allowedContentTypes = [.image, .movie]
        panneau.prompt = "Choisir"
        panneau.message = "Une photo, une vidéo, ou un dossier dont les fichiers défileront sur le voile"
        if panneau.runModal() == .OK, let url = panneau.url { imageVoile = url.path }
    }
}

private struct Agents: View {
    let garde: ControleurGarde
    @State private var rafraichir = 0

    var body: some View {
        Form {
            Section("Outils suivis") {
                ForEach(BranchementAgents.tous, id: \.nom) { outil in
                    let branche = (try? outil.estBranche(outil.lire())) ?? false
                    HStack {
                        Text(outil.nom)
                        Spacer()
                        if !outil.present {
                            Text("non installé").foregroundStyle(.secondary)
                        } else if branche {
                            Label("branché", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            Button("Débrancher") {
                                (NSApp.delegate as? Delegue)?.debrancher(outil)
                                rafraichir += 1
                            }
                        } else {
                            Button("Brancher…") {
                                (NSApp.delegate as? Delegue)?.brancher(outil)
                                rafraichir += 1
                            }
                        }
                    }
                }
                .id(rafraichir)
                Text("Chaque outil prévient Hoverguard par une URL locale `hoverguard://` ; rien ne sort du Mac.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct Alertes: View {
    @AppStorage("photoIntrus") private var photo = false
    @AppStorage("notifications") private var notifications = false
    @AppStorage("destinataire") private var destinataire = ""

    var body: some View {
        Form {
            Section("Intrus") {
                Toggle("Photo par la caméra après 2 mots de passe faux", isOn: $photo)
                Text("Désactivée par défaut. Photographier une personne peut être encadré par la loi (droit à l'image, surveillance au travail) : vérifiez avant d'activer. Photos gardées 30 jours sur ce Mac.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Ouvrir le dossier des photos") { NSWorkspace.shared.open(Camera.dossier) }
            }
            Section("Notifications sur l'iPhone (iMessage)") {
                Toggle("Activer", isOn: $notifications).disabled(destinataire.isEmpty)
                TextField("Numéro ou adresse iMessage", text: $destinataire, prompt: Text("+33 6 39 98 12 34"))
                Button("Envoyer un message d'essai") {
                    Notifications.envoyer("🛸 Hoverguard : essai réussi, les notifications arrivent bien.", a: destinataire)
                }
                .disabled(destinataire.isEmpty)
                Text("Envoyées depuis Messages sur ce Mac, vers vous-même : quand un agent attend, quand tout est fini, quand quelqu'un se trompe de mot de passe, batterie faible. Au plus une par type toutes les 5 minutes.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct Eveil: View {
    @AppStorage("ecranAllume") private var ecranAllume = false
    @AppStorage("seuilBatterie") private var seuil = 20

    var body: some View {
        Form {
            Section("Garder le Mac éveillé (sans poser la garde)") {
                Text("Choisissez la durée dans le menu de l'icône.").foregroundStyle(.secondary)
                Toggle("Garder aussi l'écran allumé", isOn: $ecranAllume)
                Picker("Arrêter sur batterie", selection: $seuil) {
                    Text("Jamais").tag(0)
                    ForEach([10, 20, 30, 50], id: \.self) { Text("À \($0) %").tag($0) }
                }
            }
            Section("Pendant la garde") {
                Text("Le Mac reste toujours éveillé, et le voile demande d'être branché quand il passe sur batterie.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct MisesAJour: View {
    // Clés lues directement par Sparkle.
    @AppStorage("SUEnableAutomaticChecks") private var verifier = true
    @AppStorage("SUAutomaticallyUpdate") private var installer = true

    var body: some View {
        Section("Mises à jour") {
            Toggle("Vérifier chaque jour s'il existe une nouvelle version", isOn: $verifier)
            Toggle("Installer les mises à jour automatiquement", isOn: $installer).disabled(!verifier)
            Button("Rechercher des mises à jour maintenant") {
                NotificationCenter.default.post(name: .rechercherMisesAJour, object: nil)
            }
            Text("Seule connexion de Hoverguard : la liste des versions publiée sur GitHub. Chaque mise à jour est signée par Utahpik et vérifiée avant d'être installée ; jamais pendant une garde.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct APropos: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
            Text("Hoverguard").font(.largeTitle.bold())
            Text("Version \(version)").foregroundStyle(.secondary)
            Text("Un drone garde votre écran pendant que vos agents IA travaillent.")
                .multilineTextAlignment(.center)
            Divider().frame(width: 220)
            Text("Développé par Utahpik").font(.headline)
            Text("© 2026 Utahpik. Hoverguard protège la vue et le clavier, il ne remplace pas le verrouillage de macOS (⌃⌘Q).")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension Notification.Name {
    /// Bouton des réglages : le délégué de l'app lance la recherche Sparkle (fenêtre « Hoverguard est à jour » ou
    /// proposition d'installer).
    static let rechercherMisesAJour = Notification.Name("com.utahpik.hoverguard.rechercherMisesAJour")
}
