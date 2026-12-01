import AppKit
import AVFoundation
import ImageIO
import SwiftUI

/// Fond du voile selon le style choisi ; les textes et la demande de mot de passe passent par-dessus (`VueVoile`).
/// Sert aussi d'aperçu dans les réglages.
struct FondVoile: View {
    let style: StyleVoile
    var images: [URL] = []
    var enVol = true
    var approche = false
    var principal = true
    var intensiteLasers = 0.35

    var body: some View {
        switch style {
        case .drone:
            VueDrone(enVol: enVol, approche: approche, principal: principal, intensiteLasers: intensiteLasers)
        case .image:
            VueImagesVoile(images: images)
        case .galerie:
            // Un autre fond à chaque garde.
            VueImagesVoile(images: images, depart: Int.random(in: 0..<max(1, images.count)))
        case .horloge:
            VueHorloge()
        case .aurore:
            VueAurore(principal: principal)
        case .radar:
            VueRadar(approche: approche, principal: principal)
        }
    }
}

// MARK: - Vos photos et vidéos

/// Une photo ou une vidéo, ou celles d'un dossier qui défilent (fondu enchaîné) : zoom très lent sur les photos,
/// vidéos en boucle et sans le son.
private struct VueImagesVoile: View {
    let images: [URL]
    @State private var index: Int

    init(images: [URL], depart: Int = 0) {
        self.images = images
        _index = State(initialValue: depart)
    }
    @State private var media: Media?

    private enum Media { case photo(CGImage), video(URL) }

    var body: some View {
        GeometryReader { g in
            ZStack {
                Color.black
                switch media {
                case .photo(let image):
                    ImageEnMouvement(image: image, taille: g.size).id(index).transition(.opacity)
                case .video(let url):
                    VideoEnBoucle(url: url).id(index).transition(.opacity)
                case nil:
                    EmptyView()
                }
                // Assombrit le bas pour que les textes restent lisibles sur n'importe quelle photo.
                LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.25), .black.opacity(0.8)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .task(id: index) {
            guard !images.isEmpty else { return }
            let url = images[index % images.count]
            let suivant: Media? = ImagesVoile.estVideo(url) ? .video(url) : await Self.charger(url).map(Media.photo)
            withAnimation(.easeInOut(duration: 1.6)) { media = suivant }
            guard images.count > 1 else { return }
            try? await Task.sleep(for: .seconds(ImagesVoile.duree))
            index = (index + 1) % images.count
        }
    }

    /// Lue hors du fil principal et réduite à la taille d'un écran : une photo de 50 Mpx ne fige pas la garde.
    private static func charger(_ url: URL) async -> CGImage? {
        await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 3200,
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }.value
    }
}

/// Vidéo plein cadre, muette, rejouée en boucle (`AVPlayerLooper`).
private struct VideoEnBoucle: NSViewRepresentable {
    let url: URL

    final class Vue: NSView {
        let lecteur = AVQueuePlayer()
        var boucle: AVPlayerLooper?
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            let couche = AVPlayerLayer(player: lecteur)
            couche.videoGravity = .resizeAspectFill
            layer = couche
        }
        required init?(coder: NSCoder) { nil }
    }

    func makeNSView(context: Context) -> Vue {
        let v = Vue()
        v.lecteur.isMuted = true
        v.lecteur.preventsDisplaySleepDuringVideoPlayback = false  // l'éveil de l'écran reste à Hoverguard
        v.boucle = AVPlayerLooper(player: v.lecteur, templateItem: AVPlayerItem(url: url))
        v.lecteur.play()
        return v
    }

    func updateNSView(_ nsView: Vue, context: Context) {}

    static func dismantleNSView(_ nsView: Vue, coordinator: ()) {
        nsView.lecteur.pause()
        nsView.boucle = nil
    }
}

private struct ImageEnMouvement: View {
    let image: CGImage
    let taille: CGSize
    @State private var zoom = false

    var body: some View {
        Image(decorative: image, scale: 1)
            .resizable()
            .scaledToFill()
            .frame(width: taille.width, height: taille.height)
            .scaleEffect(zoom ? 1.1 : 1, anchor: .center)
            .clipped()
            .onAppear { withAnimation(.linear(duration: ImagesVoile.duree + 2)) { zoom = true } }
    }
}

// MARK: - Horloge géante

private struct VueHorloge: View {
    /// L'app parle français : « mardi 1 décembre », « 09:37 », quelle que soit la langue du Mac.
    private static let francais = Locale(identifier: "fr_FR")

    var body: some View {
        GeometryReader { g in
            TimelineView(.periodic(from: .now, by: 1)) { contexte in
                VStack(spacing: g.size.height * 0.01) {
                    Text(contexte.date.formatted(.dateTime.hour().minute().locale(Self.francais)))
                        .font(.system(size: g.size.height * 0.24, weight: .ultraLight, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.92))
                    Text(contexte.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Self.francais)))
                        .font(.system(size: max(12, g.size.height * 0.032), weight: .regular, design: .rounded))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity)
                .position(x: g.size.width / 2, y: g.size.height * 0.38)
            }
        }
        .background(.black)
    }
}

// MARK: - Aurore

/// Quatre nappes de couleur qui dérivent lentement et se mélangent en lumière.
private struct VueAurore: View {
    var principal = true

    private static let nappes: [(Color, Double, Double, Double)] = [
        // couleur, vitesse, phase, taille relative
        (Color(red: 0.42, green: 0.30, blue: 0.95), 0.050, 0.0, 0.75),
        (Color(red: 0.05, green: 0.75, blue: 0.62), 0.037, 1.7, 0.70),
        (Color(red: 0.90, green: 0.25, blue: 0.55), 0.043, 3.1, 0.60),
        (Color(red: 0.10, green: 0.45, blue: 0.95), 0.031, 4.4, 0.65),
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: principal ? 1.0 / 30 : 1.0 / 15)) { contexte in
            Canvas { c, taille in
                let t = contexte.date.timeIntervalSinceReferenceDate
                c.fill(Path(CGRect(origin: .zero, size: taille)), with: .color(.black))
                c.blendMode = .plusLighter
                let cote = max(taille.width, taille.height)
                for (couleur, vitesse, phase, relative) in Self.nappes {
                    let x = taille.width * (0.5 + 0.34 * sin(t * vitesse + phase))
                    let y = taille.height * (0.42 + 0.26 * cos(t * vitesse * 1.3 + phase * 0.7))
                    let rayon = cote * relative * (0.9 + 0.1 * sin(t * vitesse * 2 + phase))
                    let centre = CGPoint(x: x, y: y)
                    c.fill(Path(ellipseIn: CGRect(x: x - rayon, y: y - rayon, width: rayon * 2, height: rayon * 2)),
                           with: .radialGradient(Gradient(colors: [couleur.opacity(0.42), couleur.opacity(0.12), .clear]),
                                                 center: centre, startRadius: 0, endRadius: rayon))
                }
            }
        }
    }
}

// MARK: - Radar

/// Écran de surveillance : un balayage tourne et fait briller quelques échos. Orange quand quelqu'un approche.
/// Aucun nombre d'agents : le compteur a été retiré de tout affichage (jugé peu fiable).
private struct VueRadar: View {
    let approche: Bool
    var principal = true

    private static let periode = 4.0

    var body: some View {
        TimelineView(.animation(minimumInterval: principal ? 1.0 / 30 : 1.0 / 15)) { contexte in
            Canvas { c, taille in
                dessiner(c, taille, t: contexte.date.timeIntervalSinceReferenceDate)
            }
        }
        .overlay(alignment: .topLeading) { bandeau("ZONE SOUS GARDE") }
        .overlay(alignment: .topTrailing) { bandeau("BALAYAGE 360°") }
        .background(.black)
    }

    private var teinte: Color { approche ? Color(red: 1, green: 0.6, blue: 0.18) : Color(red: 0.08, green: 0.8, blue: 1) }

    private func bandeau(_ texte: String) -> some View {
        Text(texte)
            .font(.system(size: 13, weight: .medium, design: .monospaced))
            .tracking(2)
            .foregroundStyle(teinte.opacity(0.75))
            .padding(28)
    }

    private func dessiner(_ c: GraphicsContext, _ taille: CGSize, t: Double) {
        // Au-dessus des textes du bas, même sur un écran peu haut.
        let centre = CGPoint(x: taille.width / 2, y: taille.height * 0.36)
        let rayon = min(taille.width, taille.height) * 0.28
        let cercle = { (r: CGFloat) in Path(ellipseIn: CGRect(x: centre.x - r, y: centre.y - r, width: r * 2, height: r * 2)) }

        // Grille : anneaux, axes et graduations.
        for i in 1...4 { c.stroke(cercle(rayon * CGFloat(i) / 4), with: .color(teinte.opacity(i == 4 ? 0.45 : 0.18)), lineWidth: 1) }
        var axes = Path()
        axes.move(to: CGPoint(x: centre.x - rayon, y: centre.y)); axes.addLine(to: CGPoint(x: centre.x + rayon, y: centre.y))
        axes.move(to: CGPoint(x: centre.x, y: centre.y - rayon)); axes.addLine(to: CGPoint(x: centre.x, y: centre.y + rayon))
        c.stroke(axes, with: .color(teinte.opacity(0.14)), lineWidth: 1)
        var graduations = Path()
        for degre in stride(from: 0, to: 360, by: 5) {
            let a = Double(degre) * .pi / 180
            let long: CGFloat = degre % 30 == 0 ? 12 : 5
            graduations.move(to: CGPoint(x: centre.x + cos(a) * rayon, y: centre.y + sin(a) * rayon))
            graduations.addLine(to: CGPoint(x: centre.x + cos(a) * (rayon + long), y: centre.y + sin(a) * (rayon + long)))
        }
        c.stroke(graduations, with: .color(teinte.opacity(0.35)), lineWidth: 1)

        // Balayage : traînée en dégradé conique, puis le trait lumineux.
        let angle = (t.truncatingRemainder(dividingBy: Self.periode) / Self.periode) * 2 * .pi
        c.fill(cercle(rayon), with: .conicGradient(
            Gradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.72),
                             .init(color: teinte.opacity(0.32), location: 1)]),
            center: centre, angle: .radians(angle)))
        var trait = Path()
        trait.move(to: centre)
        trait.addLine(to: CGPoint(x: centre.x + cos(angle) * rayon, y: centre.y + sin(angle) * rayon))
        c.stroke(trait, with: .color(teinte.opacity(0.9)), lineWidth: 2)

        // Échos décoratifs, à des places fixes : ils brillent au passage du balayage puis s'éteignent.
        for i in 0..<4 {
            let a = Double(i) * 2.399963 + 0.6                        // angle d'or : bien répartis
            let r = rayon * (0.3 + 0.6 * CGFloat((Double(i) * 0.618).truncatingRemainder(dividingBy: 1)))
            let ecart = (angle - a).truncatingRemainder(dividingBy: 2 * .pi)
            let depuis = (ecart < 0 ? ecart + 2 * .pi : ecart) / (2 * .pi) * Self.periode
            let eclat = 0.25 + 0.75 * exp(-depuis / 1.2)
            let p = CGPoint(x: centre.x + cos(a) * r, y: centre.y + sin(a) * r)
            c.fill(Path(ellipseIn: CGRect(x: p.x - 14, y: p.y - 14, width: 28, height: 28)),
                   with: .radialGradient(Gradient(colors: [teinte.opacity(0.5 * eclat), .clear]), center: p, startRadius: 0, endRadius: 14))
            c.fill(Path(ellipseIn: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)), with: .color(teinte.opacity(eclat)))
        }
        // Point central.
        c.fill(cercle(4), with: .color(teinte))
    }
}
