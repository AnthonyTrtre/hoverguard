namespace Hoverguard.Coeur;

/// <summary>Ce que montre le voile derrière les textes. Mêmes valeurs (clé <c>styleVoile</c>) que la version macOS.</summary>
public static class StylesVoile
{
    public const string Drone = "drone", Image = "image", Horloge = "horloge", Aurore = "aurore", Radar = "radar";

    public static readonly IReadOnlyList<string> Tous = [Drone, Image, Horloge, Aurore, Radar];

    public static string Titre(string style) => style switch
    {
        Image => "Votre image",
        Horloge => "Horloge géante",
        Aurore => "Aurore",
        Radar => "Radar",
        _ => "Drone",
    };

    /// <summary>Style inconnu, ou « Votre image » sans aucune image lisible : le drone reprend la garde.</summary>
    public static string Effectif(string? style, int images)
    {
        var s = style is not null && Tous.Contains(style) ? style : Drone;
        return s == Image && images == 0 ? Drone : s;
    }
}

/// <summary>Images du style « Votre image » (<c>imageVoile</c>) : un fichier, ou les images d'un dossier (sans ses
/// sous-dossiers, par ordre alphabétique, 500 au plus). Lues sur le disque seulement, jamais sur le réseau.
/// Formats que WebView2 sait afficher (pas de HEIC sous Windows).</summary>
public static class ImagesVoile
{
    public static readonly IReadOnlySet<string> Extensions = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        { ".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp" };
    public const int Maximum = 500;
    /// <summary>Durée de chaque image d'un dossier, en secondes.</summary>
    public const int Duree = 30;

    public static bool EstImage(string chemin) => Extensions.Contains(Path.GetExtension(chemin));

    public static IReadOnlyList<string> Lister(string? chemin)
    {
        if (string.IsNullOrWhiteSpace(chemin)) return [];
        try
        {
            if (File.Exists(chemin)) return EstImage(chemin) ? [Path.GetFullPath(chemin)] : [];
            if (!Directory.Exists(chemin)) return [];
            return Directory.EnumerateFiles(chemin)
                .Where(f => EstImage(f) && !Path.GetFileName(f).StartsWith('.')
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
        _ => "image/jpeg",
    };
}
