import { buildApp } from "./app.js";
import { createDb } from "./db/database.js";
import { ensureDefaultCollections } from "./services/defaultCollection.js";
import { programmerLaPurge } from "./services/retention.js";
import { chargerLaCle, definirLaCle } from "./services/secretAtRest.js";
import { avertissementDOrigine } from "./services/webauthn.js";
import { etatDeLInscription, lireLInscription } from "./services/inscription.js";
import { amorcageEnAttente, lireLeJetonDAmorcage } from "./services/amorcage.js";
import { lireLesLimites, lireLesRelaisDeConfiance } from "./services/reseau.js";

const PORT = Number(process.env.PORT ?? 3000);

// Sélection SQLite (dev) / PostgreSQL (prod via DATABASE_URL) + création du schéma : asynchrone.
try {
  // La clé de chiffrement au repos, AVANT toute lecture de la base : sans elle,
  // un secret TOTP déjà chiffré serait illisible et la 2FA échouerait sans
  // raison apparente.
  //
  // ELLE EST FACULTATIVE, ET C'EST DÉLIBÉRÉ. Faire échouer le démarrage sans
  // clé casserait toute instance auto-hébergée qui monte de version — un
  // correctif de sécurité qui met les gens dehors n'en est pas un. Sans clé, le
  // serveur tourne comme avant : les secrets restent en clair, les anciens
  // restent lisibles.
  //
  // Mais il le DIT, à chaque démarrage et non une fois. Le mode de défaillance
  // qu'on cherche à éviter n'est pas l'absence de clé, c'est de croire que le
  // chiffrement s'applique alors qu'il ne s'applique pas.
  // Une valeur illisible arrête tout ici, avant d'écouter : voir services/inscription.ts.
  lireLInscription();
  // Même règle pour le jeton d'amorçage : trop court, le serveur ne démarre pas.
  lireLeJetonDAmorcage();
  // Et pour les relais de confiance et les plafonds du limiteur : voir services/reseau.ts.
  const relais = lireLesRelaisDeConfiance();
  const limites = lireLesLimites();

  const cle = chargerLaCle(process.env.MFA_SECRET_KEY);
  definirLaCle(cle);

  const db = await createDb();
  // Rattrapage des organisations antérieures à la collection par défaut. Idempotent : sans effet
  // dès le deuxième démarrage, puisqu'elles ont alors une collection.
  const backfilled = await ensureDefaultCollections(db);
  const app = buildApp(db);
  if (!cle) {
    app.log.warn(
      "MFA_SECRET_KEY absente : le secret du second facteur est stocké EN CLAIR. " +
        "Quiconque lit la base peut générer les codes 2FA de tous les comptes. " +
        "Poser une clé : openssl rand -hex 32",
    );
  }
  // Même raisonnement que pour la clé au repos, et même remède : ne pas empêcher de démarrer,
  // mais ne pas laisser croire non plus. Sans cette ligne, l'oubli de WEBAUTHN_ORIGIN ne se
  // découvre qu'au clic d'un utilisateur sur « ajouter une passkey », et les journaux du serveur
  // sont muets parce que le navigateur refuse la cérémonie avant d'appeler quoi que ce soit.
  const oubli = avertissementDOrigine();
  if (oubli) {
    app.log.warn(oubli);
  }
  // Ce que le limiteur compte, dit au démarrage : un relais oublié ne se voit pas
  // autrement, puisque tout répond normalement jusqu'au premier 429 injuste.
  app.log.info(
    `Limiteur : ${limites.global} requêtes/min par client, ${limites.connexion} pour ` +
      "l'inscription et la connexion ; adresse du client lue dans X-Forwarded-For " +
      (relais.length > 0 ? `quand le pair est un relais de confiance (${relais.join(", ")})` : "jamais (none)"),
  );
  const inscription = await etatDeLInscription(db);
  const origine = {
    environment: "fixée par GHOSTPASS_REGISTRATION",
    admin: "choisie dans la vue d'administration",
    default: "par défaut",
  }[inscription.source];
  app.log.info(
    inscription.registration === "open"
      ? `Inscription OUVERTE (${origine}) : n'importe qui peut créer un compte`
      : `Inscription fermée (${origine})`,
  );
  // Jamais le jeton lui-même : seulement qu'il est attendu.
  if (await amorcageEnAttente(db)) {
    app.log.info(
      "Amorçage en attente : aucun compte, le premier exige GHOSTPASS_BOOTSTRAP_TOKEN (lien d'activation)",
    );
  }
  if (backfilled > 0) {
    app.log.info(
      `Collection par défaut créée pour ${backfilled} organisation(s) sans collection`,
    );
  }
  // Purge des traces : au démarrage puis toutes les six heures. Rien ne la
  // déclenchait auparavant, et `login_events` gardait une IP par connexion
  // sans borne de temps.
  programmerLaPurge(db, (r) => {
    if (r.loginEvents > 0 || r.auditLog > 0)
      app.log.info(
        `Rétention : ${r.loginEvents} connexion(s) et ${r.auditLog} entrée(s) d'audit purgées`,
      );
  });

  const address = await app.listen({ port: PORT, host: "0.0.0.0" });
  app.log.info(`GhostPass server à l'écoute sur ${address}`);
  // eslint-disable-next-line no-console
  console.log(`GhostPass server à l'écoute sur ${address}`);
} catch (err) {
  // eslint-disable-next-line no-console
  console.error(err);
  process.exit(1);
}
