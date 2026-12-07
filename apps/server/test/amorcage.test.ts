import { test } from "node:test";
import assert from "node:assert/strict";
import { buildApp } from "../src/app.js";
import { openDatabase, type DB } from "../src/db/database.js";
import { jetonCorrect, lireLeJetonDAmorcage } from "../src/services/amorcage.js";

// Une instance livrée par un hébergeur est en ligne avant l'arrivée de son client. Sans jeton
// d'amorçage, le premier venu qui trouvait l'adresse créait le premier compte.

const JETON = "a".repeat(20) + "jeton-de-test-0123456789";
const ADMIN = "admin@acme.example";

function inscription(email: string, bootstrapToken?: string) {
  return {
    email,
    masterPasswordHash: `client-auth-hash-${email}`,
    kdfParams: JSON.stringify({ mem_cost_kib: 65536, time_cost: 3, parallelism: 4 }),
    encryptedUserKey: "2.bm9uY2U.Y2lwaGVy",
    encryptedPrivateKey: "2.bm9uY2Uy.Y2lwaGVyMg",
    publicKey: "cHVibGlja2V5LWJhc2U2NA",
    ...(bootstrapToken === undefined ? {} : { bootstrapToken }),
  };
}

const VARIABLES = [
  "GHOSTPASS_BOOTSTRAP_TOKEN",
  "GHOSTPASS_ADMIN_EMAILS",
  "GHOSTPASS_REGISTRATION",
] as const;

async function avec<T>(
  env: Partial<Record<(typeof VARIABLES)[number], string>>,
  f: () => Promise<T>,
): Promise<T> {
  const avant = Object.fromEntries(VARIABLES.map((k) => [k, process.env[k]]));
  for (const k of VARIABLES) {
    if (env[k] === undefined) delete process.env[k];
    else process.env[k] = env[k];
  }
  try {
    return await f();
  } finally {
    for (const k of VARIABLES) {
      if (avant[k] === undefined) delete process.env[k];
      else process.env[k] = avant[k];
    }
  }
}

async function inscrire(db: DB, corps: object) {
  const app = buildApp(db);
  const res = await app.inject({ method: "POST", url: "/api/auth/register", payload: corps });
  const config = await app.inject({ method: "GET", url: "/api/config" });
  await app.close();
  return { statut: res.statusCode, corps: res.json(), registration: config.json().registration };
}

async function nombreDeComptes(db: DB): Promise<number> {
  return (await db.selectFrom("users").select("id").execute()).length;
}

test("sans la variable, rien ne change : inscription ouverte, aucun jeton demandé", async () => {
  await avec({}, async () => {
    const db = openDatabase(":memory:");
    const r = await inscrire(db, inscription("premier@example.com"));
    assert.equal(r.statut, 201);
    assert.equal(r.registration, "open");
  });
});

test("amorçage : sans jeton ou avec un faux, le premier compte est refusé", async () => {
  await avec({ GHOSTPASS_BOOTSTRAP_TOKEN: JETON }, async () => {
    const db = openDatabase(":memory:");
    for (const jeton of [undefined, "", "faux", JETON.slice(0, -1), JETON + "x"]) {
      const r = await inscrire(db, inscription(ADMIN, jeton));
      assert.equal(r.statut, 403, `jeton ${JSON.stringify(jeton)}`);
      assert.equal(r.corps.code, "bootstrap_required");
      // Les clients mobiles ne connaissent que open/closed : pendant l'amorçage, fermée.
      assert.equal(r.registration, "closed");
    }
    assert.equal(await nombreDeComptes(db), 0);
  });
});

test("amorçage : le bon jeton crée le premier compte, même inscription fermée", async () => {
  await avec(
    { GHOSTPASS_BOOTSTRAP_TOKEN: JETON, GHOSTPASS_ADMIN_EMAILS: ADMIN, GHOSTPASS_REGISTRATION: "closed" },
    async () => {
      const db = openDatabase(":memory:");
      const r = await inscrire(db, inscription(ADMIN, JETON));
      assert.equal(r.statut, 201);
      assert.ok(r.corps.token);
      assert.equal(await nombreDeComptes(db), 1);
    },
  );
});

test("amorçage : le bon jeton avec une adresse qui n'est pas l'administrateur est refusé", async () => {
  await avec({ GHOSTPASS_BOOTSTRAP_TOKEN: JETON, GHOSTPASS_ADMIN_EMAILS: ADMIN }, async () => {
    const db = openDatabase(":memory:");
    const r = await inscrire(db, inscription("intrus@example.com", JETON));
    assert.equal(r.statut, 403);
    assert.equal(r.corps.code, "bootstrap_email");
    assert.equal(await nombreDeComptes(db), 0);
    // Le refus ne consomme rien : l'administrateur attendu passe ensuite.
    assert.equal((await inscrire(db, inscription(ADMIN.toUpperCase(), JETON))).statut, 201);
  });
});

test("après le premier compte, le jeton ne sert plus et l'inscription est fermée par défaut", async () => {
  await avec({ GHOSTPASS_BOOTSTRAP_TOKEN: JETON }, async () => {
    const db = openDatabase(":memory:");
    assert.equal((await inscrire(db, inscription(ADMIN, JETON))).statut, 201);

    const avecJeton = await inscrire(db, inscription("deuxieme@example.com", JETON));
    assert.equal(avecJeton.statut, 403);
    assert.equal(avecJeton.corps.code, "registration_closed");
    assert.equal(avecJeton.registration, "closed");

    const sansJeton = await inscrire(db, inscription("troisieme@example.com"));
    assert.equal(sansJeton.statut, 403);
    assert.equal(await nombreDeComptes(db), 1);
  });
});

test("après le premier compte, une inscription ouverte explicitement se passe du jeton", async () => {
  await avec({ GHOSTPASS_BOOTSTRAP_TOKEN: JETON, GHOSTPASS_REGISTRATION: "open" }, async () => {
    const db = openDatabase(":memory:");
    // Ouverte par l'environnement, mais l'amorçage passe quand même par le jeton.
    assert.equal((await inscrire(db, inscription(ADMIN))).statut, 403);
    assert.equal((await inscrire(db, inscription(ADMIN, JETON))).statut, 201);
    const r = await inscrire(db, inscription("collegue@example.com"));
    assert.equal(r.statut, 201);
    assert.equal(r.registration, "open");
  });
});

test("deux inscriptions simultanées avec le jeton ne font qu'un premier compte", async () => {
  await avec({ GHOSTPASS_BOOTSTRAP_TOKEN: JETON }, async () => {
    const db = openDatabase(":memory:");
    const app = buildApp(db);
    const reponses = await Promise.all(
      ["un@example.com", "deux@example.com", "trois@example.com"].map((email) =>
        app.inject({ method: "POST", url: "/api/auth/register", payload: inscription(email, JETON) }),
      ),
    );
    await app.close();
    assert.deepEqual(
      reponses.map((r) => r.statusCode).sort(),
      [201, 403, 403],
    );
    assert.equal(await nombreDeComptes(db), 1);
    // Le verrou ne survit pas à l'inscription.
    const verrou = await db
      .selectFrom("instance_settings")
      .select("key")
      .where("key", "=", "bootstrap_lock")
      .executeTakeFirst();
    assert.equal(verrou, undefined);
  });
});

test("un jeton trop court est refusé au démarrage, sans que le message ne le cite", () => {
  const court = "secret-trop-court";
  assert.throws(
    () => lireLeJetonDAmorcage(court),
    (e: Error) => /GHOSTPASS_BOOTSTRAP_TOKEN/.test(e.message) && !e.message.includes(court),
  );
  assert.equal(lireLeJetonDAmorcage(""), null);
  assert.equal(lireLeJetonDAmorcage("   "), null);
  assert.equal(lireLeJetonDAmorcage(undefined), null);
  assert.equal(lireLeJetonDAmorcage(` ${JETON} `), JETON);
});

test("la comparaison du jeton refuse tout ce qui n'est pas exactement lui", () => {
  assert.equal(jetonCorrect(JETON, JETON), true);
  assert.equal(jetonCorrect(undefined, JETON), false);
  assert.equal(jetonCorrect("", JETON), false);
  assert.equal(jetonCorrect(JETON.toUpperCase(), JETON), false);
});
