import { createHash, randomBytes, timingSafeEqual } from "node:crypto";
import type { DB } from "../db/database.js";

/**
 * Le jeton d'amorçage : qui a le droit de créer le PREMIER compte d'une instance.
 *
 * **Le problème.** Une instance livrée par un hébergeur (« Héberger par StackOps ») est en
 * ligne avant que son client n'arrive. Entre les deux, l'inscription est ouverte, et le
 * premier venu qui trouve l'adresse crée le premier compte, celui que `GHOSTPASS_ADMIN_EMAILS`
 * ne protège pas puisqu'il suffit de taper l'adresse attendue. Fermer l'inscription ne marche
 * pas non plus : le client ne pourrait plus créer le sien.
 *
 * **La réponse.** L'hébergeur pose `GHOSTPASS_BOOTSTRAP_TOKEN` et envoie au client un lien qui
 * le porte. Tant que l'instance n'a aucun compte, l'inscription exige ce jeton, quel que soit
 * le réglage ouvert/fermé : c'est le jeton qui décide. Le premier compte créé, le jeton ne
 * sert plus à rien, et l'inscription suit les règles habituelles, à ceci près que par défaut
 * elle est alors FERMÉE (voir `inscription.ts`) : une instance hébergée n'a pas à être ouverte
 * à Internet, son administrateur l'ouvre depuis sa vue s'il le veut.
 *
 * **Le jeton ne protège pas le coffre.** Il ne choisit pas le mot de passe maître : le client
 * le choisit lui-même dans son navigateur, et l'hébergeur ne le connaît jamais. Il dit
 * seulement qui peut s'inscrire en premier.
 *
 * Sans la variable, rien ne change : c'est le cas de toutes les instances existantes.
 */

/// En dessous, un jeton se devine. 32 caractères, c'est ce que produit `openssl rand -hex 16` :
/// le minimum raisonnable, sans gêner personne.
export const LONGUEUR_MINIMALE = 32;

/// Le jeton configuré, ou `null` quand la variable est vide ou absente. Une valeur trop courte
/// fait échouer le démarrage, comme une valeur illisible de `GHOSTPASS_REGISTRATION` : un
/// hébergeur qui croit son instance protégée par un jeton de 6 caractères est plus exposé
/// que s'il n'en avait pas.
///
/// Le message d'erreur ne cite JAMAIS la valeur : il finit dans les journaux.
export function lireLeJetonDAmorcage(
  valeur = process.env.GHOSTPASS_BOOTSTRAP_TOKEN,
): string | null {
  const v = valeur?.trim() ?? "";
  if (v === "") return null;
  if (v.length < LONGUEUR_MINIMALE) {
    throw new Error(
      `GHOSTPASS_BOOTSTRAP_TOKEN fait ${v.length} caractères : il en faut au moins ` +
        `${LONGUEUR_MINIMALE} (par exemple \`openssl rand -hex 32\`). Le serveur refuse de ` +
        "démarrer plutôt que de laisser croire l'instance protégée.",
    );
  }
  return v;
}

/// Un jeton est-il configuré, valide ou non ? Sert au défaut de l'inscription : une valeur
/// illisible a déjà arrêté le démarrage, et si elle apparaît sous un processus lancé, fermer
/// reste l'erreur la moins coûteuse.
export function jetonDAmorcageConfigure(valeur = process.env.GHOSTPASS_BOOTSTRAP_TOKEN): boolean {
  return (valeur?.trim() ?? "") !== "";
}

/// Le jeton à exiger maintenant : configuré ET instance sans aucun compte. Hors de là, `null`,
/// et l'inscription suit ses règles habituelles.
export async function amorcageEnAttente(db: DB): Promise<string | null> {
  let jeton: string | null;
  try {
    jeton = lireLeJetonDAmorcage();
  } catch {
    // Valeur devenue illisible sous un processus lancé : un jeton tiré au hasard, que
    // personne ne peut présenter, donc personne ne s'inscrit en premier. Le démarrage
    // suivant le dira.
    return randomBytes(32).toString("hex");
  }
  if (!jeton) return null;
  return (await unCompteExiste(db)) ? null : jeton;
}

export async function unCompteExiste(db: DB): Promise<boolean> {
  return (await db.selectFrom("users").select("id").limit(1).executeTakeFirst()) !== undefined;
}

/// Comparaison à temps constant. Les empreintes égalisent les longueurs : `timingSafeEqual`
/// refuse deux tampons de tailles différentes, et ce refus rapide dirait la longueur du jeton.
export function jetonCorrect(fourni: string | undefined, attendu: string): boolean {
  if (typeof fourni !== "string" || fourni === "") return false;
  const a = createHash("sha256").update(fourni.trim()).digest();
  const b = createHash("sha256").update(attendu).digest();
  return timingSafeEqual(a, b);
}

const VERROU = "bootstrap_lock";

/**
 * Crée le premier compte, et garantit qu'il n'y en a qu'un.
 *
 * Deux inscriptions simultanées avec le bon jeton (un double clic, un lien ouvert deux fois)
 * verraient toutes deux « aucun compte » et créeraient deux premiers comptes. Le verrou est
 * une ligne de `instance_settings` posée dans la transaction : sa clé primaire fait attendre
 * la seconde transaction jusqu'à la fin de la première. Elle recompte alors, voit le compte
 * créé, et renonce.
 *
 * La ligne est retirée dans la même transaction : elle ne survit jamais à une inscription, ni
 * réussie (retirée) ni échouée (annulée avec le reste).
 *
 * Renvoie `false` quand un compte existe déjà : l'appelant retombe sur les règles habituelles.
 */
export async function creerLePremierCompte(
  db: DB,
  creer: (trx: DB) => Promise<void>,
): Promise<boolean> {
  return await db.transaction().execute(async (trx) => {
    const pose = await trx
      .insertInto("instance_settings")
      .values({ key: VERROU, value: "1", updated_at: Date.now() })
      .onConflict((oc) => oc.column("key").doNothing())
      .executeTakeFirst();
    if (Number(pose.numInsertedOrUpdatedRows ?? 0) === 0) return false;
    if (await unCompteExiste(trx)) {
      await trx.deleteFrom("instance_settings").where("key", "=", VERROU).execute();
      return false;
    }
    await creer(trx);
    await trx.deleteFrom("instance_settings").where("key", "=", VERROU).execute();
    return true;
  });
}
