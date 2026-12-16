import type { FastifyInstance } from "fastify";
import { z } from "zod";
import type { DB } from "../db/database.js";
import {
  generateAuthenticationOptions,
  verifyAuthenticationResponse,
} from "@simplewebauthn/server";
import { loginEvents, sessions, users, webauthnCredentials } from "../db/repositories.js";
import { inscriptionOuverte } from "../services/inscription.js";
import { RP_ID, getAllowedOrigins, putChallenge, takeChallenge } from "../services/webauthn.js";
import { makeAuthenticate } from "../plugins/auth.js";
import { recordAudit } from "../services/audit.js";
import {
  createSessionToken,
  dummyVerify,
  hashServerSecret,
  hashSessionToken,
  newId,
  normalizeEmail,
  verifyServerSecret,
} from "../services/security.js";
import { verifierLeSecondFacteur } from "../services/mfa.js";
import { COMPTE_SUSPENDU, adminsDeLInstance } from "../services/administration.js";
import { amorcageEnAttente, creerLePremierCompte, jetonCorrect } from "../services/amorcage.js";
import type { Limites } from "../services/reseau.js";

const SESSION_TTL_MS = 1000 * 60 * 60 * 24 * 7; // 7 jours
const DEFAULT_KDF_PARAMS = JSON.stringify({
  mem_cost_kib: 65536,
  time_cost: 3,
  parallelism: 4,
});

const registerSchema = z.object({
  email: z.string().email(),
  masterPasswordHash: z.string().min(1),
  kdfParams: z.string().min(1),
  encryptedUserKey: z.string().min(1),
  encryptedPrivateKey: z.string().min(1),
  publicKey: z.string().min(1),
  // Le jeton du lien d'activation, pour le premier compte d'une instance hébergée. Ignoré
  // hors amorçage. Borné : il est haché, et rien ne justifie de hacher un mégaoctet.
  bootstrapToken: z.string().max(512).optional(),
});

const preloginSchema = z.object({ email: z.string().email() });
const loginSchema = z.object({
  email: z.string().email(),
  masterPasswordHash: z.string().min(1),
  totpCode: z.string().optional(),
  webauthnResponse: z.any().optional(),
});

export function registerAuthRoutes(app: FastifyInstance, db: DB, limites: Limites): void {
  const authenticate = makeAuthenticate(db);

  // Enregistre une connexion (historique / détection d'anomalies).
  const recordLogin = async (req: { ip: string; headers: Record<string, unknown> }, userId: string) => {
    const ua = String(req.headers["user-agent"] ?? "inconnu").slice(0, 300);
    return await loginEvents.record(db, { id: newId(), userId, ip: req.ip, userAgent: ua });
  };

  // Inscription : stocke les blobs chiffrés et ouvre une session.
  app.post(
    "/api/auth/register",
    { config: { rateLimit: { max: limites.connexion, timeWindow: "1 minute" } } },
    async (req, reply) => {
    const userId = newId();
    const creer = (cible: DB, body: z.infer<typeof registerSchema>, email: string) => {
      const { hash, salt } = hashServerSecret(body.masterPasswordHash);
      return users.create(cible, {
        id: userId,
        email,
        kdfParams: body.kdfParams,
        serverPasswordHash: hash,
        passwordSalt: salt,
        encryptedUserKey: body.encryptedUserKey,
        encryptedPrivateKey: body.encryptedPrivateKey,
        publicKey: body.publicKey,
      });
    };

    // Amorçage : instance sans compte et jeton configuré. Le jeton décide seul, avant le
    // réglage ouvert/fermé : c'est ce qui permet de livrer une instance fermée et d'y faire
    // entrer son client. Voir services/amorcage.ts.
    const jeton = await amorcageEnAttente(db);
    let premier = false;
    if (jeton) {
      const parsed = registerSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "requête invalide" });
      }
      const body = parsed.data;
      const email = normalizeEmail(body.email);
      if (!jetonCorrect(body.bootstrapToken, jeton)) {
        return reply
          .code(403)
          .send({ error: "jeton d'amorçage requis", code: "bootstrap_required" });
      }
      // Le jeton dit QUI peut s'inscrire ; l'adresse dit SOUS QUEL NOM. Sans ce contrôle, un
      // lien d'activation transféré ferait un premier compte qui n'est pas administrateur, et
      // l'instance n'aurait plus personne pour l'administrer.
      const admins = adminsDeLInstance();
      if (admins.size > 0 && !admins.has(email)) {
        return reply.code(403).send({
          error: "cette adresse n'est pas celle de l'administrateur attendu",
          code: "bootstrap_email",
        });
      }
      premier = await creerLePremierCompte(db, (trx) => creer(trx, body, email));
      // `false` : un autre premier compte est passé juste avant. Le jeton ne vaut plus rien,
      // l'inscription suit maintenant ses règles habituelles, plus bas.
    }

    if (!premier) {
      // Fermée par l'hébergeur (environnement ou vue d'administration). Refusé ici même si
      // le client masque déjà le bouton : un client n'est pas une frontière.
      if (!(await inscriptionOuverte(db))) {
        return reply.code(403).send({ error: "inscription fermée", code: "registration_closed" });
      }
      const parsed = registerSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "requête invalide" });
      }
      const body = parsed.data;
      const email = normalizeEmail(body.email);

      if (await users.findByEmail(db, email)) {
        return reply.code(409).send({ error: "email déjà utilisé" });
      }
      await creer(db, body, email);
    }

    await recordLogin(req, userId);
    const { token, tokenHash } = createSessionToken();
    await sessions.create(db, { id: newId(), userId, tokenHash, ttlMs: SESSION_TTL_MS });
    return reply.code(201).send({ userId, token });
  });

  // Pré-login : renvoie les paramètres KDF nécessaires au client pour dériver son hash.
  // Pour un email inconnu, on renvoie des paramètres par défaut (anti-énumération).
  app.post(
    "/api/auth/prelogin",
    { config: { rateLimit: { max: 20, timeWindow: "1 minute" } } },
    async (req, reply) => {
    const parsed = preloginSchema.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({ error: "requête invalide" });
    }
    const user = await users.findByEmail(db, normalizeEmail(parsed.data.email));
    return reply.send({ kdfParams: user ? user.kdf_params : DEFAULT_KDF_PARAMS });
  });

  // Connexion : vérifie le hash et renvoie le token + les blobs pour déverrouiller le coffre.
  app.post(
    "/api/auth/login",
    { config: { rateLimit: { max: limites.connexion, timeWindow: "1 minute" } } },
    async (req, reply) => {
    const parsed = loginSchema.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({ error: "requête invalide" });
    }
    const { masterPasswordHash, totpCode, webauthnResponse } = parsed.data;
    const email = normalizeEmail(parsed.data.email);
    const user = await users.findByEmail(db, email);
    // Réponse générique + scrypt à temps égal même si l'email est inconnu (anti-énumération
    // par timing : on ne court-circuite pas le coût scrypt).
    if (!user) {
      dummyVerify(masterPasswordHash);
      return reply.code(401).send({ error: "identifiants invalides" });
    }
    if (!verifyServerSecret(masterPasswordHash, user.server_password_hash, user.password_salt)) {
      return reply.code(401).send({ error: "identifiants invalides" });
    }

    // Second facteur. Priorité à WebAuthn (clé de sécurité) si l'utilisateur en a enregistré une,
    // sinon TOTP. Le master password a déjà été vérifié → pas d'oracle d'énumération ici.
    const creds = await webauthnCredentials.listByUser(db, user.id);
    if (creds.length > 0) {
      if (!webauthnResponse) {
        const options = await generateAuthenticationOptions({
          rpID: RP_ID,
          allowCredentials: creds.map((c) => ({
            id: c.id,
            transports: c.transports ? (JSON.parse(c.transports) as never) : undefined,
          })),
          userVerification: "preferred",
        });
        await putChallenge(db, `auth:${user.id}`, options.challenge);
        return reply.code(401).send({ mfaRequired: true, mfaType: "webauthn", options });
      }
      const expectedChallenge = await takeChallenge(db, `auth:${user.id}`);
      const cred =
        typeof webauthnResponse?.id === "string"
          ? await webauthnCredentials.findById(db, webauthnResponse.id)
          : undefined;
      if (!expectedChallenge || !cred || cred.user_id !== user.id) {
        return reply.code(401).send({ error: "authentification 2FA échouée" });
      }
      try {
        const v = await verifyAuthenticationResponse({
          response: webauthnResponse,
          expectedChallenge,
          // Toutes les origines autorisées, pas seulement la principale.
          //
          // `passkey.ts` le faisait déjà des deux côtés ; ici et à
          // l'enregistrement d'une clé, la vérification restait sur `ORIGIN`
          // seul. Conséquence : une personne dont le second facteur est une
          // clé de sécurité ne pouvait pas se connecter depuis l'extension
          // — origine `chrome-extension://…` — ni depuis aucun client à
          // origine non standard. Le TOTP passait, la clé non, sans que rien
          // ne l'explique à l'écran.
          expectedOrigin: getAllowedOrigins(),
          expectedRPID: RP_ID,
          requireUserVerification: false,
          credential: {
            id: cred.id,
            publicKey: new Uint8Array(Buffer.from(cred.public_key, "base64url")),
            counter: cred.counter,
            transports: cred.transports ? (JSON.parse(cred.transports) as never) : undefined,
          },
        });
        if (!v.verified) return reply.code(401).send({ error: "authentification 2FA échouée" });
        await webauthnCredentials.updateCounter(db, cred.id, v.authenticationInfo.newCounter);
      } catch {
        return reply.code(401).send({ error: "authentification 2FA échouée" });
      }
    } else if (user.mfa_enabled) {
      const verdict = await verifierLeSecondFacteur(db, user, totpCode);
      if (!verdict.ok) {
        // 429 et non 401 pour un compte bloqué : ce n'est pas « mauvais code »,
        // c'est « trop d'essais ». Les confondre fait tourner un client
        // légitime en boucle sur une saisie qui ne peut plus aboutir, et ne dit
        // pas à son propriétaire que quelqu'un s'acharne sur son compte.
        if (verdict.raison === "bloque") {
          return reply.code(429).send({
            error: "trop d'essais sur le second facteur",
            mfaRequired: true,
            mfaType: "totp",
            lockedUntil: verdict.jusqua,
          });
        }
        // Même message pour « code requis », « code faux » et « code rejoué » :
        // distinguer le rejeu dirait à qui vient de capter un code qu'il a bien
        // capté un code.
        return reply
          .code(401)
          .send({ error: "code 2FA requis ou invalide", mfaRequired: true, mfaType: "totp" });
      }
    }

    // Après la preuve du mot de passe et du second facteur, jamais avant : répondre
    // « suspendu » à qui ne connaît que l'adresse lui dirait que le compte existe.
    if (user.suspended_at) return reply.code(403).send(COMPTE_SUSPENDU);
    await recordLogin(req, user.id);
    const { token, tokenHash } = createSessionToken();
    await sessions.create(db, { id: newId(), userId: user.id, tokenHash, ttlMs: SESSION_TTL_MS });
    await recordAudit(db, req, "login.password", { userId: user.id, actorEmail: user.email });
    return reply.send({
      token,
      kdfParams: user.kdf_params,
      encryptedUserKey: user.encrypted_user_key,
      encryptedPrivateKey: user.encrypted_private_key,
    });
  });

  // Historique des connexions (appareil/IP/date) — pour repérer un accès inhabituel.
  app.get("/api/account/activity", { preHandler: authenticate }, async (req) => {
    const events = await loginEvents.listByUser(db, req.currentUser!.id);
    return {
      events: events.map((e) => ({
        ip: e.ip,
        userAgent: e.user_agent,
        newDevice: e.new_device === 1,
        createdAt: e.created_at,
      })),
    };
  });

  // Déconnexion : révoque la session courante (le token n'est plus valide ensuite).
  app.post("/api/auth/logout", async (req, reply) => {
    const header = req.headers.authorization;
    if (header?.startsWith("Bearer ")) {
      const hash = hashSessionToken(header.slice("Bearer ".length).trim());
      const u = await sessions.findValidUser(db, hash);
      await sessions.deleteByTokenHash(db, hash);
      if (u) await recordAudit(db, req, "logout", { userId: u.id, actorEmail: u.email });
    }
    return reply.code(204).send();
  });
}
