// Le lien d'activation d'une instance hébergée : `https://<instance>/#bootstrap=<jeton>`.
//
// Le jeton voyage dans le FRAGMENT (`#`), pas dans la requête (`?`). Un navigateur n'envoie
// jamais le fragment au serveur : il n'apparaît donc ni dans les journaux d'accès du serveur
// web, ni dans ceux d'un proxy, ni dans un en-tête Referer. `?bootstrap=` est accepté aussi,
// pour un lien écrit à la main, mais c'est la forme à éviter.
//
// Dans les deux cas, l'écran retire le jeton de l'adresse dès qu'il l'a lu : laissé dans la
// barre, il finirait dans l'historique, ou dans une capture d'écran envoyée au support.

const CLE = "bootstrap";

export interface AdresseLue {
  /** Le jeton, ou `null` si l'adresse n'en porte pas. */
  jeton: string | null;
  /** L'adresse à remettre dans la barre, sans le jeton. `null` : rien à réécrire. */
  propre: string | null;
}

export function lireLeLienDActivation(adresse: {
  pathname: string;
  search: string;
  hash: string;
}): AdresseLue {
  const fragment = new URLSearchParams(adresse.hash.replace(/^#/, ""));
  const requete = new URLSearchParams(adresse.search);
  const jeton = (fragment.get(CLE) ?? requete.get(CLE))?.trim() || null;
  if (!fragment.has(CLE) && !requete.has(CLE)) return { jeton: null, propre: null };

  // Seule la partie qui porte le jeton est réécrite : repasser un `#section` ordinaire par
  // URLSearchParams le rendrait en `#section=`.
  const sans = (p: URLSearchParams, brut: string, signe: string) => {
    if (!p.has(CLE)) return brut;
    p.delete(CLE);
    const reste = p.toString();
    return reste ? `${signe}${reste}` : "";
  };
  return {
    jeton,
    propre: adresse.pathname + sans(requete, adresse.search, "?") + sans(fragment, adresse.hash, "#"),
  };
}
