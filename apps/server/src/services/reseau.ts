import { isIP } from "node:net";

/**
 * D'où vient une requête, et combien elle a le droit d'en faire.
 *
 * GhostPass tourne derrière au moins un relais : le nginx de l'image `-web`, et devant
 * lui le terminateur TLS de l'hébergeur (Caddy chez StackOps). Sans `trustProxy`,
 * Fastify prend pour adresse du client celle du pair TCP, c'est-à-dire **nginx**. Le
 * limiteur comptait donc tout le monde dans le même seau : mesuré le 2026-12-07 sur une
 * instance hébergée, quinze personnes partageaient les 10 connexions par minute de
 * `/api/auth/login` et les 100 requêtes par minute du plafond global. La onzième
 * connexion de la minute, celle de n'importe qui, recevait un 429.
 *
 * Le remède est de lire `X-Forwarded-For`, mais **seulement quand il vient d'un relais
 * qu'on connaît**. Un en-tête posé par le client lui-même ne vaut rien : s'y fier
 * laisserait chacun choisir son adresse, donc son seau, donc contourner le limiteur.
 * Fastify (proxy-addr) remonte la chaîne de droite à gauche et s'arrête à la première
 * adresse qui n'est pas un relais de confiance : c'est elle, le client.
 *
 * Par défaut, la confiance va au bouclage et aux adresses privées (`loopback`,
 * `uniquelocal` : 10/8, 172.16/12, 192.168/16, fc00::/7). Ce sont celles des réseaux de
 * conteneurs, podman (10.88/16, puis 10.89/16 et au-delà) comme Docker (172.17/16…),
 * c'est-à-dire celles de nginx et de la passerelle du réseau de l'instance. Une adresse
 * publique n'est jamais crue sur parole.
 *
 * Ce défaut ne convient pas à une instance que des clients joignent DIRECTEMENT depuis un
 * réseau privé, sans relais devant nginx : leur adresse serait prise pour celle d'un
 * relais, et l'en-tête qu'ils posent serait lu. Ces instances règlent
 * `GHOSTPASS_TRUSTED_PROXIES` sur l'adresse exacte de leurs relais.
 *
 * **Jamais « tout le monde ».** `true`, `*` ou `all` font échouer le démarrage : une
 * confiance sans borne est exactement le contournement décrit plus haut, et Fastify
 * l'accepterait sans un mot.
 */
export const RELAIS_PAR_DEFAUT = ["loopback", "uniquelocal"] as const;

const REFUSES = new Set(["true", "*", "all"]);

const NOMS = new Set(["loopback", "linklocal", "uniquelocal"]);

function relaisLisible(p: string): boolean {
  if (NOMS.has(p)) return true;
  const [adresse, prefixe, ...reste] = p.split("/");
  if (reste.length > 0 || adresse === undefined) return false;
  const famille = isIP(adresse);
  if (famille === 0) return false;
  if (prefixe === undefined) return true;
  if (!/^\d{1,3}$/.test(prefixe)) return false;
  return Number(prefixe) <= (famille === 4 ? 32 : 128);
}

/// Une plage de longueur 0 (`0.0.0.0/0`, `::/0`) contient toutes les adresses.
function toutes(p: string): boolean {
  return /\/0+$/.test(p);
}

/// Les relais de confiance, lus dans `GHOSTPASS_TRUSTED_PROXIES` : adresses, plages CIDR
/// ou noms de proxy-addr (`loopback`, `linklocal`, `uniquelocal`), séparés par des
/// virgules ou des espaces. Vide ou absente : le défaut ci-dessus. `none` : aucun relais,
/// l'adresse du pair TCP fait foi (un GhostPass exposé sans relais devant lui).
export function lireLesRelaisDeConfiance(
  valeur = process.env.GHOSTPASS_TRUSTED_PROXIES,
): string[] {
  const v = valeur?.trim() ?? "";
  if (v === "") return [...RELAIS_PAR_DEFAUT];
  const parties = v.split(/[\s,]+/).filter((p) => p !== "");
  if (parties.length === 1 && parties[0]!.toLowerCase() === "none") return [];
  for (const p of parties) {
    if (REFUSES.has(p.toLowerCase()) || toutes(p)) {
      throw new Error(
        `GHOSTPASS_TRUSTED_PROXIES contient « ${p} » : faire confiance à toute adresse ` +
          "laisserait chaque client choisir la sienne, et contourner le limiteur. Donner " +
          "l'adresse ou la plage de vos relais (ex. 10.89.0.0/16).",
      );
    }
  }
  // Fastify (proxy-addr) lève sur une adresse illisible, mais à la construction de
  // l'application et sans nommer la variable. C'est au démarrage qu'on veut l'apprendre,
  // et avec son nom.
  const illisible = parties.find((p) => !relaisLisible(p));
  if (illisible !== undefined) {
    throw new Error(
      `GHOSTPASS_TRUSTED_PROXIES contient « ${illisible} », illisible. Attendu : adresses ` +
        "ou plages CIDR séparées par des virgules (10.89.0.0/16, ::1), ou loopback, " +
        "linklocal, uniquelocal, ou none.",
    );
  }
  return parties;
}

/**
 * Les plafonds du limiteur, par adresse de client et par minute.
 *
 * Réglables parce qu'une adresse n'est pas une personne : un bureau derrière un NAT
 * présente une seule adresse pour toute une équipe, et dix connexions par minute peuvent
 * y être justes un lundi matin. Le défaut reste celui d'avant.
 */
export interface Limites {
  /// Toutes les routes qui n'ont pas de plafond propre (`GHOSTPASS_RATE_LIMIT_MAX`).
  global: number;
  /// `/api/auth/register` et `/api/auth/login` (`GHOSTPASS_RATE_LIMIT_AUTH_MAX`).
  connexion: number;
}

function entier(nom: string, valeur: string | undefined, defaut: number): number {
  const v = valeur?.trim() ?? "";
  if (v === "") return defaut;
  if (!/^\d+$/.test(v) || Number(v) < 1) {
    throw new Error(
      `${nom} vaut « ${valeur} » : un nombre entier de requêtes par minute, au moins 1, ` +
        "est attendu. Le serveur refuse de démarrer plutôt que de deviner une limite.",
    );
  }
  return Number(v);
}

export function lireLesLimites(env: NodeJS.ProcessEnv = process.env): Limites {
  return {
    global: entier("GHOSTPASS_RATE_LIMIT_MAX", env.GHOSTPASS_RATE_LIMIT_MAX, 100),
    connexion: entier("GHOSTPASS_RATE_LIMIT_AUTH_MAX", env.GHOSTPASS_RATE_LIMIT_AUTH_MAX, 10),
  };
}
