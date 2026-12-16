/// Le limiteur compte-t-il par CLIENT, et non par relais ?
///
/// Il comptait par relais. Sans `trustProxy`, Fastify prenait pour adresse celle du pair
/// TCP, c'est-à-dire le nginx de l'image `-web` : sur une instance hébergée, mesuré le
/// 2026-12-07, tous les utilisateurs partageaient les 10 connexions par minute de
/// `/api/auth/login`. Le onzième à se connecter dans la minute recevait un 429.
///
/// Les tests rejouent la chaîne réelle : Caddy pose `X-Forwarded-For: <client>`, nginx y
/// ajoute l'adresse de son propre pair (la passerelle du réseau podman), et l'API voit
/// nginx comme pair TCP. Ils vérifient aussi l'autre sens, celui qui compte autant : un
/// en-tête posé par un pair qui n'est PAS un relais de confiance ne doit rien changer.
import { test } from "node:test";
import assert from "node:assert/strict";
import { buildApp } from "../src/app.js";
import { openDatabase } from "../src/db/database.js";
import { lireLesLimites, lireLesRelaisDeConfiance } from "../src/services/reseau.js";

/// Adresses de l'instance hébergée : nginx et la passerelle du réseau podman de l'appli.
const NGINX = "10.89.1.3";
const PASSERELLE = "10.89.1.1";

const PLAFOND_LOGIN = 10;

function connexion(
  app: ReturnType<typeof buildApp>,
  pair: string,
  xff?: string,
): Promise<{ statusCode: number }> {
  return app.inject({
    method: "POST",
    url: "/api/auth/login",
    remoteAddress: pair,
    headers: xff === undefined ? {} : { "x-forwarded-for": xff },
    payload: { email: "inconnu@example.org", masterPasswordHash: "peu-importe" },
  });
}

async function avecEnv<T>(env: Record<string, string | undefined>, f: () => Promise<T>): Promise<T> {
  const avant: Record<string, string | undefined> = {};
  for (const [k, v] of Object.entries(env)) {
    avant[k] = process.env[k];
    if (v === undefined) delete process.env[k];
    else process.env[k] = v;
  }
  try {
    return await f();
  } finally {
    for (const [k, v] of Object.entries(avant)) {
      if (v === undefined) delete process.env[k];
      else process.env[k] = v;
    }
  }
}

test("derrière Caddy et nginx, deux clients ont chacun leur seau", async () => {
  const app = buildApp(openDatabase(":memory:"));
  // Le premier client épuise son plafond…
  const codes: number[] = [];
  for (let i = 0; i < PLAFOND_LOGIN + 1; i++) {
    codes.push((await connexion(app, NGINX, `203.0.113.7, ${PASSERELLE}`)).statusCode);
  }
  assert.equal(codes[PLAFOND_LOGIN], 429, `codes obtenus : ${codes.join(",")}`);
  // … et le second, qui arrive par le MÊME nginx, n'en hérite pas.
  const autre = await connexion(app, NGINX, `198.51.100.23, ${PASSERELLE}`);
  assert.equal(autre.statusCode, 401);
  await app.close();
});

test("l'adresse retenue est celle du client, pas celle d'un relais", async () => {
  const app = buildApp(openDatabase(":memory:"));
  app.get("/test/ip", async (req) => ({ ip: req.ip }));
  const r = await app.inject({
    method: "GET",
    url: "/test/ip",
    remoteAddress: NGINX,
    headers: { "x-forwarded-for": `203.0.113.7, ${PASSERELLE}` },
  });
  assert.equal(r.json().ip, "203.0.113.7");
  await app.close();
});

test("un X-Forwarded-For posé par un pair public est ignoré", async () => {
  // Sans relais devant lui, un client qui forge l'en-tête choisirait son seau à chaque
  // requête, et le limiteur ne limiterait plus rien.
  const app = buildApp(openDatabase(":memory:"));
  const attaquant = "192.0.2.66";
  const codes: number[] = [];
  for (let i = 0; i < PLAFOND_LOGIN + 2; i++) {
    codes.push((await connexion(app, attaquant, `203.0.113.${i + 1}`)).statusCode);
  }
  assert.equal(codes.filter((c) => c === 429).length, 2, `codes obtenus : ${codes.join(",")}`);
  await app.close();
});

test("un client qui forge l'en-tête derrière les relais ne change pas de seau", async () => {
  // Caddy ne transmet pas l'en-tête d'un client inconnu, mais nginx, lui, ajoute à ce
  // qu'il reçoit. Si un client glisse sa propre valeur, seule l'adresse la plus à droite
  // qui n'est pas un relais compte : la sienne, telle que le premier relais l'a vue.
  const app = buildApp(openDatabase(":memory:"));
  const codes: number[] = [];
  for (let i = 0; i < PLAFOND_LOGIN + 1; i++) {
    codes.push(
      (await connexion(app, NGINX, `198.51.100.${i + 1}, 203.0.113.7, ${PASSERELLE}`)).statusCode,
    );
  }
  assert.equal(codes[PLAFOND_LOGIN], 429, `codes obtenus : ${codes.join(",")}`);
  await app.close();
});

test("GHOSTPASS_TRUSTED_PROXIES restreint la confiance à ce qu'elle nomme", async () => {
  await avecEnv({ GHOSTPASS_TRUSTED_PROXIES: "10.89.7.0/24" }, async () => {
    const app = buildApp(openDatabase(":memory:"));
    app.get("/test/ip", async (req) => ({ ip: req.ip }));
    const nomme = await app.inject({
      method: "GET",
      url: "/test/ip",
      remoteAddress: "10.89.7.3",
      headers: { "x-forwarded-for": "203.0.113.7" },
    });
    assert.equal(nomme.json().ip, "203.0.113.7");
    // Privé mais pas nommé : plus de confiance par défaut.
    const autre = await app.inject({
      method: "GET",
      url: "/test/ip",
      remoteAddress: "10.89.8.3",
      headers: { "x-forwarded-for": "203.0.113.7" },
    });
    assert.equal(autre.json().ip, "10.89.8.3");
    await app.close();
  });
});

test("les plafonds se règlent par l'environnement", async () => {
  await avecEnv({ GHOSTPASS_RATE_LIMIT_AUTH_MAX: "3" }, async () => {
    const app = buildApp(openDatabase(":memory:"));
    const codes: number[] = [];
    for (let i = 0; i < 4; i++) codes.push((await connexion(app, "192.0.2.10")).statusCode);
    assert.deepEqual(codes, [401, 401, 401, 429]);
    await app.close();
  });
});

test("la confiance sans borne est refusée au démarrage", () => {
  for (const v of ["true", "*", "all", "0.0.0.0/0", "::/0", "10.0.0.0/8, 0.0.0.0/0"]) {
    assert.throws(() => lireLesRelaisDeConfiance(v), /GHOSTPASS_TRUSTED_PROXIES/, v);
  }
});

test("une adresse illisible est refusée au démarrage, avec le nom de la variable", () => {
  for (const v of ["10.89.0.0/33", "pas-une-ip", "10.0.0.0/8/1", "::1/129"]) {
    assert.throws(() => lireLesRelaisDeConfiance(v), /GHOSTPASS_TRUSTED_PROXIES/, v);
  }
});

test("relais : défaut, liste, et none", () => {
  assert.deepEqual(lireLesRelaisDeConfiance(undefined), ["loopback", "uniquelocal"]);
  assert.deepEqual(lireLesRelaisDeConfiance("  "), ["loopback", "uniquelocal"]);
  assert.deepEqual(lireLesRelaisDeConfiance("10.89.0.0/16, ::1 loopback"), [
    "10.89.0.0/16",
    "::1",
    "loopback",
  ]);
  assert.deepEqual(lireLesRelaisDeConfiance("none"), []);
});

test("plafonds : défaut, valeur, et refus de ce qui n'est pas un entier positif", () => {
  assert.deepEqual(lireLesLimites({}), { global: 100, connexion: 10 });
  assert.deepEqual(
    lireLesLimites({ GHOSTPASS_RATE_LIMIT_MAX: "300", GHOSTPASS_RATE_LIMIT_AUTH_MAX: "30" }),
    { global: 300, connexion: 30 },
  );
  for (const v of ["0", "-1", "dix", "1.5"]) {
    assert.throws(() => lireLesLimites({ GHOSTPASS_RATE_LIMIT_AUTH_MAX: v }), /AUTH_MAX/, v);
  }
});

test("/health dit la version de l'image", async () => {
  await avecEnv({ GHOSTPASS_VERSION: "v0.2.1" }, async () => {
    const app = buildApp(openDatabase(":memory:"));
    const r = await app.inject({ method: "GET", url: "/health" });
    assert.deepEqual(r.json(), { status: "ok", version: "v0.2.1" });
    await app.close();
  });
  await avecEnv({ GHOSTPASS_VERSION: undefined }, async () => {
    const app = buildApp(openDatabase(":memory:"));
    const r = await app.inject({ method: "GET", url: "/health" });
    assert.deepEqual(r.json(), { status: "ok", version: "dev" });
    await app.close();
  });
});
