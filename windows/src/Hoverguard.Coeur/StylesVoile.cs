namespace Hoverguard.Coeur;

/// <summary>Ce que montre le voile derrière les textes. Mêmes valeurs (clé <c>styleVoile</c>) que la version macOS.</summary>
public static class StylesVoile
{
    public const string Drone = "drone", Galerie = "galerie", Image = "image", Horloge = "horloge", Aurore = "aurore", Radar = "radar";

    public static readonly IReadOnlyList<string> Tous = [Drone, Galerie, Image, Horloge, Aurore, Radar];

    public static string Titre(string style) => style switch
    {
        Galerie => "Galerie Hoverguard",
        Image => "Vos photos et vidéos",
        Horloge => "Horloge géante",
        Aurore => "Aurore",
        Radar => "Radar",
        _ => "Drone",
    };

    /// <summary>Style inconnu, ou galerie / photos et vidéos sans aucun fichier lisible : le drone reprend la garde.</summary>
    public static string Effectif(string? style, int images)
    {
        var s = style is not null && Tous.Contains(style) ? style : Drone;
        return (s == Image || s == Galerie) && images == 0 ? Drone : s;
    }
}

/// <summary>Photos et vidéos du style « Vos photos et vidéos » (<c>imageVoile</c>) : un fichier, ou ceux d'un dossier
/// (sans ses sous-dossiers, par ordre alphabétique, 500 au plus). Lus sur le disque seulement, jamais sur le réseau.
/// Formats que WebView2 sait afficher (pas de HEIC ni de MOV sous Windows).</summary>
public static class ImagesVoile
{
    public static readonly IReadOnlySet<string> Extensions = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        { ".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp" };
    /// <summary>Vidéos jouées en boucle, sans le son.</summary>
    public static readonly IReadOnlySet<string> Videos = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        { ".mp4", ".m4v", ".webm" };
    public const int Maximum = 500;
    /// <summary>Durée de chaque image d'un dossier, en secondes.</summary>
    public const int Duree = 30;

    public static bool EstImage(string chemin) => Extensions.Contains(Path.GetExtension(chemin));
    public static bool EstVideo(string chemin) => Videos.Contains(Path.GetExtension(chemin));
    public static bool EstMedia(string chemin) => EstImage(chemin) || EstVideo(chemin);

    /// <summary>« p » pour une photo, « v » pour une vidéo, dans l'ordre de la liste : la page sait quoi créer.</summary>
    public static string Types(IReadOnlyList<string> fichiers) => string.Concat(fichiers.Select(f => EstVideo(f) ? 'v' : 'p'));

    public static IReadOnlyList<string> Lister(string? chemin)
    {
        if (string.IsNullOrWhiteSpace(chemin)) return [];
        try
        {
            if (File.Exists(chemin)) return EstMedia(chemin) ? [Path.GetFullPath(chemin)] : [];
            if (!Directory.Exists(chemin)) return [];
            return Directory.EnumerateFiles(chemin)
                .Where(f => EstMedia(f) && !Path.GetFileName(f).StartsWith('.')
                            && !File.GetAttributes(f).HasFlag(FileAttributes.Hidden))
                .OrderBy(f => Path.GetFileName(f), StringComparer.OrdinalIgnoreCase)
                .Take(Maximum)
                .ToList();
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException or NotSupportedException)
        {
            return [];
        }
    }

    public static string TypeMime(string chemin) => Path.GetExtension(chemin).ToLowerInvariant() switch
    {
        ".png" => "image/png",
        ".webp" => "image/webp",
        ".gif" => "image/gif",
        ".bmp" => "image/bmp",
        ".mp4" or ".m4v" => "video/mp4",
        ".webm" => "video/webm",
        _ => "image/jpeg",
    };
}
