// Styles du voile autres que le drone : votre image, horloge géante, aurore, radar.
// Mêmes textes et mêmes messages que drone.js ; mêmes dessins que macos/Sources/StylesVoile.swift.
'use strict';

const parametres = new URLSearchParams(location.search);
const style = ['image', 'horloge', 'aurore', 'radar'].includes(parametres.get('style')) ? parametres.get('style') : 'horloge';
const principal = parametres.get('principal') !== '0';
// « p » = photo, « v » = vidéo, dans l'ordre des fichiers servis par Hoverguard (image-voile/<n>).
const types = (parametres.get('types') ?? '').replace(/[^pv]/g, '').slice(0, 500);
const nbImages = types.length;
// Fonds de la galerie embarqués (fonds/<n>, un autre départ à chaque garde) ou fichiers de l'utilisateur.
const galerie = parametres.get('source') === 'fonds';
const duree = Math.min(600, Math.max(5, parseInt(parametres.get('duree') ?? '30', 10) || 30));
const IPS_MAX = principal ? 30 : 15;
const $ = (id) => document.getElementById(id);
const etat = { enVol: true, approche: false };

function envoyer(message) { try { window.chrome?.webview?.postMessage(message); } catch { /* hors de Hoverguard */ } }
function montrer(...ids) { ids.forEach(id => $(id).classList.remove('cache-style')); }
const francais = (options) => new Intl.DateTimeFormat('fr-FR', options);

// ── Vos photos et vidéos ────────────────────────────────────────────────────────────────────────────────────────────
function demarrerImages() {
  montrer('photoA', 'photoB', 'assombri');
  document.documentElement.style.setProperty('--duree', `${duree + 2}s`);
  const calques = [$('photoA'), $('photoB')];
  let devant = 0, index = galerie ? Math.floor(Math.random() * Math.max(1, nbImages)) : 0, echecs = 0;
  function afficher(remplir) {
    echecs = 0;
    const nouveau = calques[1 - devant], ancien = calques[devant];
    nouveau.classList.remove('zoom', 'visible');
    remplir(nouveau);
    void nouveau.offsetWidth;  // repart de l'échelle 1 avant le zoom
    nouveau.classList.add('visible', 'zoom');
    ancien.classList.remove('visible');
    // L'ancienne vidéo s'arrête une fois le fondu fini : un seul décodage à la fois.
    setTimeout(() => { if (!ancien.classList.contains('visible')) ancien.querySelector('video')?.remove(); }, 1800);
    devant = 1 - devant;
    if (nbImages > 1) setTimeout(suivante, duree * 1000);
  }
  // Fichier disparu ou illisible : on passe au suivant (sans boucler à l'infini sur un dossier vide).
  const rater = () => { if (++echecs < nbImages) suivante(); };
  function suivante() {
    if (nbImages === 0) return;
    const n = index % nbImages, url = `${galerie ? 'fonds' : 'image-voile'}/${n}`;
    index = (index + 1) % nbImages;
    if (types[n] === 'v') {
      const video = Object.assign(document.createElement('video'), { muted: true, loop: true, autoplay: true, playsInline: true });
      video.addEventListener('canplay', () => afficher(calque => {
        calque.querySelector('video')?.remove();
        calque.style.backgroundImage = 'none';
        calque.appendChild(video);
      }), { once: true });
      video.addEventListener('error', rater, { once: true });
      video.src = url;
      video.play().catch(() => {});
    } else {
      const image = new Image();
      image.onload = () => afficher(calque => {
        calque.querySelector('video')?.remove();
        calque.style.backgroundImage = `url("${url}")`;
      });
      image.onerror = rater;
      image.src = url;
    }
  }
  suivante();
}

// ── Horloge géante ──────────────────────────────────────────────────────────────────────────────────────────────────
function demarrerHorloge() {
  montrer('horloge');
  $('heure').classList.add('cache-style');  // l'heure est déjà au centre
  const heure = francais({ hour: '2-digit', minute: '2-digit' }), jour = francais({ weekday: 'long', day: 'numeric', month: 'long' });
  const maj = () => { const d = new Date(); $('grandeHeure').textContent = heure.format(d); $('date').textContent = jour.format(d); };
  maj();
  setInterval(maj, 1000);
}

// ── Aurore et radar : dessin sur une toile, cadence plafonnée ───────────────────────────────────────────────────────
const toile = $('toile');
const c = toile.getContext('2d');
let echelle = 1;
function dimensionner() {
  // L'aurore est floue par nature : demi-résolution, quatre fois moins de pixels à remplir.
  echelle = style === 'aurore' ? 0.5 : Math.min(window.devicePixelRatio || 1, principal ? 1.5 : 1);
  toile.width = Math.round(innerWidth * echelle);
  toile.height = Math.round(innerHeight * echelle);
}

const NAPPES = [
  // [r, v, b], vitesse, phase, taille relative
  [[107, 77, 242], 0.050, 0.0, 0.75],
  [[13, 191, 158], 0.037, 1.7, 0.70],
  [[230, 64, 140], 0.043, 3.1, 0.60],
  [[26, 115, 242], 0.031, 4.4, 0.65],
];
function dessinerAurore(t) {
  const l = toile.width, h = toile.height, cote = Math.max(l, h);
  c.globalCompositeOperation = 'source-over';
  c.fillStyle = '#000';
  c.fillRect(0, 0, l, h);
  c.globalCompositeOperation = 'lighter';
  for (const [[r, v, b], vitesse, phase, relative] of NAPPES) {
    const x = l * (0.5 + 0.34 * Math.sin(t * vitesse + phase));
    const y = h * (0.42 + 0.26 * Math.cos(t * vitesse * 1.3 + phase * 0.7));
    const rayon = cote * relative * (0.9 + 0.1 * Math.sin(t * vitesse * 2 + phase));
    const g = c.createRadialGradient(x, y, 0, x, y, rayon);
    g.addColorStop(0, `rgba(${r},${v},${b},0.42)`);
    g.addColorStop(0.5, `rgba(${r},${v},${b},0.12)`);
    g.addColorStop(1, `rgba(${r},${v},${b},0)`);
    c.fillStyle = g;
    c.fillRect(x - rayon, y - rayon, rayon * 2, rayon * 2);
  }
}

const PERIODE = 4;
function dessinerRadar(t) {
  const l = toile.width, h = toile.height, k = echelle;
  const teinte = etat.approche ? [255, 153, 46] : [20, 204, 255];
  const couleur = (a) => `rgba(${teinte[0]},${teinte[1]},${teinte[2]},${a})`;
  // Au-dessus des textes du bas, même sur un écran peu haut.
  const cx = l / 2, cy = h * 0.36, rayon = Math.min(l, h) * 0.28;
  c.clearRect(0, 0, l, h);
  c.lineWidth = k;
  for (let i = 1; i <= 4; i++) {
    c.strokeStyle = couleur(i === 4 ? 0.45 : 0.18);
    c.beginPath(); c.arc(cx, cy, (rayon * i) / 4, 0, Math.PI * 2); c.stroke();
  }
  c.strokeStyle = couleur(0.14);
  c.beginPath(); c.moveTo(cx - rayon, cy); c.lineTo(cx + rayon, cy); c.moveTo(cx, cy - rayon); c.lineTo(cx, cy + rayon); c.stroke();
  c.strokeStyle = couleur(0.35);
  c.beginPath();
  for (let d = 0; d < 360; d += 5) {
    const a = (d * Math.PI) / 180, long = (d % 30 === 0 ? 12 : 5) * k;
    c.moveTo(cx + Math.cos(a) * rayon, cy + Math.sin(a) * rayon);
    c.lineTo(cx + Math.cos(a) * (rayon + long), cy + Math.sin(a) * (rayon + long));
  }
  c.stroke();

  // Balayage : traînée en dégradé conique, puis le trait lumineux.
  const angle = ((t % PERIODE) / PERIODE) * Math.PI * 2;
  const trainee = c.createConicGradient(angle, cx, cy);
  trainee.addColorStop(0, couleur(0));
  trainee.addColorStop(0.72, couleur(0));
  trainee.addColorStop(1, couleur(0.32));
  // Le dégradé part du trait et tourne dans le même sens : il finit, au plus lumineux, juste derrière lui.
  c.fillStyle = trainee;
  c.beginPath(); c.arc(cx, cy, rayon, 0, Math.PI * 2); c.fill();
  c.strokeStyle = couleur(0.9);
  c.lineWidth = 2 * k;
  c.beginPath(); c.moveTo(cx, cy); c.lineTo(cx + Math.cos(angle) * rayon, cy + Math.sin(angle) * rayon); c.stroke();

  // Échos décoratifs, à des places fixes : ils brillent au passage du balayage puis s'éteignent. Aucun nombre
  // d'agents : le compteur a été retiré de tout affichage (jugé peu fiable).
  for (let i = 0; i < 4; i++) {
    const a = i * 2.399963 + 0.6;
    const r = rayon * (0.3 + 0.6 * ((i * 0.618) % 1));
    let ecart = (angle - a) % (Math.PI * 2);
    if (ecart < 0) ecart += Math.PI * 2;
    const eclat = 0.25 + 0.75 * Math.exp(-((ecart / (Math.PI * 2)) * PERIODE) / 1.2);
    const x = cx + Math.cos(a) * r, y = cy + Math.sin(a) * r;
    const halo = c.createRadialGradient(x, y, 0, x, y, 14 * k);
    halo.addColorStop(0, couleur(0.5 * eclat)); halo.addColorStop(1, couleur(0));
    c.fillStyle = halo;
    c.beginPath(); c.arc(x, y, 14 * k, 0, Math.PI * 2); c.fill();
    c.fillStyle = couleur(eclat);
    c.beginPath(); c.arc(x, y, 3.5 * k, 0, Math.PI * 2); c.fill();
  }
  c.fillStyle = couleur(1);
  c.beginPath(); c.arc(cx, cy, 4 * k, 0, Math.PI * 2); c.fill();
}

function demarrerToile(dessiner) {
  montrer('toile');
  dimensionner();
  addEventListener('resize', dimensionner);
  let precedent = 0, images = 0, mesure = performance.now(), pret = false;
  const intervalle = 1000 / IPS_MAX;
  function boucle(maintenant) {
    requestAnimationFrame(boucle);
    if (maintenant - precedent < intervalle - 2) return;
    precedent = maintenant;
    dessiner(Date.now() / 1000);
    images++;
    if (!pret) { pret = true; envoyer({ pret: true }); }
    if (maintenant - mesure > 5000) {
      envoyer({ ips: Math.round((images * 10000) / (maintenant - mesure)) / 10 });
      images = 0;
      mesure = maintenant;
    }
  }
  requestAnimationFrame(boucle);
}

// ── Textes et messages de Hoverguard ────────────────────────────────────────────────────────────────────────────────
const petiteHeure = francais({ hour: '2-digit', minute: '2-digit' });
function heure() { $('heure').textContent = petiteHeure.format(new Date()); }
heure();
setInterval(heure, 10_000);

function appliquer(m) {
  etat.enVol = !!m.enVol;
  etat.approche = !!m.approche;
  document.body.classList.toggle('approche', etat.approche);
  $('phrase').textContent = m.phrase ?? '';
  $('compteur').textContent = m.compteur ?? '';
  $('compteur').classList.toggle('actif', etat.enVol);
  $('equipe').textContent = m.equipe ?? '';
  $('batterie').textContent = m.batterie ?? '';
  $('textes').classList.toggle('cache', etat.approche);
  $('aide').textContent = etat.approche ? 'Échap pour laisser le voile surveiller' : 'Appuyez sur une touche pour vous identifier';
}

window.chrome?.webview?.addEventListener('message', (e) => appliquer(e.data));

switch (style) {
  case 'image': demarrerImages(); break;
  case 'aurore': demarrerToile(dessinerAurore); break;
  case 'radar': montrer('zone', 'agents'); demarrerToile(dessinerRadar); break;
  default: demarrerHorloge();
}
// Sans boucle de dessin (image, horloge), la page est prête dès son premier affichage.
if (style === 'image' || style === 'horloge') requestAnimationFrame(() => envoyer({ pret: true }));

if (!window.chrome?.webview) {
  // Ouverte seule dans un navigateur (développement) : démonstration.
  appliquer({ phrase: 'Ici, on bosse. Admirez avec les yeux seulement 😉', compteur: '', equipe: '', enVol: true });
}
