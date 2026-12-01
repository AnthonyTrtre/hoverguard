namespace Hoverguard.Tests;

public class StylesVoileTests
{
    [Fact]
    public void StyleInconnuOuImageAbsenteDonneLeDrone()
    {
        Assert.Equal("drone", StylesVoile.Effectif(null, 0));
        Assert.Equal("drone", StylesVoile.Effectif("n'importe quoi", 3));
        Assert.Equal("drone", StylesVoile.Effectif("image", 0));
        Assert.Equal("image", StylesVoile.Effectif("image", 1));
        Assert.Equal("radar", StylesVoile.Effectif("radar", 0));
        // Mêmes valeurs que la version macOS (clé partagée « styleVoile »).
        Assert.Equal(new[] { "drone", "galerie", "image", "horloge", "aurore", "radar" }, StylesVoile.Tous);
        Assert.Equal("drone", StylesVoile.Effectif("galerie", 0));
        Assert.Equal("galerie", StylesVoile.Effectif("galerie", 10));
    }

    [Fact]
    public void ImagesDUnFichierOuDUnDossier()
    {
        var dossier = Path.Combine(Path.GetTempPath(), "voile-" + Guid.NewGuid());
        Directory.CreateDirectory(Path.Combine(dossier, "sous-dossier.jpg"));
        try
        {
            foreach (var nom in new[] { "b.JPG", "a2.png", "a10.webp", "c.mp4", "film.mov", "photo.heic", "notes.txt", ".cachee.png" })
                File.WriteAllBytes(Path.Combine(dossier, nom), [1]);
            Assert.Equal(new[] { "a10.webp", "a2.png", "b.JPG", "c.mp4" }, ImagesVoile.Lister(dossier).Select(f => Path.GetFileName(f)));
            Assert.Equal("pppv", ImagesVoile.Types(ImagesVoile.Lister(dossier)));
            Assert.Single(ImagesVoile.Lister(Path.Combine(dossier, "b.JPG")));
            Assert.Empty(ImagesVoile.Lister(Path.Combine(dossier, "notes.txt")));
            Assert.Empty(ImagesVoile.Lister(Path.Combine(dossier, "absente.png")));
            Assert.Empty(ImagesVoile.Lister(""));
            Assert.Equal("image/png", ImagesVoile.TypeMime("x.PNG"));
            Assert.Equal("video/mp4", ImagesVoile.TypeMime("x.mp4"));
        }
        finally { Directory.Delete(dossier, true); }
    }

    [Fact]
    public void ReglagesAbimesRevenusAuDrone()
    {
        var chemin = Path.Combine(Path.GetTempPath(), "reglages-" + Guid.NewGuid() + ".json");
        try
        {
            File.WriteAllText(chemin, """{ "styleVoile": "inconnu", "imageVoile": "  C:\\photos  " }""");
            var r = Reglages.Charger(chemin);
            Assert.Equal("drone", r.StyleVoile);
            Assert.Equal("C:\\photos", r.ImageVoile);
        }
        finally { File.Delete(chemin); }
    }
}
