// Le lien d'activation d'une instance hébergée porte le jeton d'amorçage. Ce que ces tests
// surveillent : qu'on le lise aux deux endroits possibles, et surtout qu'il DISPARAISSE de
// l'adresse, sans emporter le reste avec lui.

import { test } from "node:test";
import assert from "node:assert/strict";
import { lireLeLienDActivation } from "../src/lib/amorcage";

const JETON = "0123456789abcdef0123456789abcdef";

test("le jeton se lit dans le fragment, et l'adresse propre n'en garde rien", () => {
  const r = lireLeLienDActivation({ pathname: "/", search: "", hash: `#bootstrap=${JETON}` });
  assert.equal(r.jeton, JETON);
  assert.equal(r.propre, "/");
});

test("la forme ?bootstrap= est lue aussi, et retirée de la même façon", () => {
  const r = lireLeLienDActivation({ pathname: "/", search: `?bootstrap=${JETON}`, hash: "" });
  assert.equal(r.jeton, JETON);
  assert.equal(r.propre, "/");
});

test("retirer le jeton ne retire pas le reste de l'adresse", () => {
  const r = lireLeLienDActivation({
    pathname: "/inscription",
    search: `?lang=fr&bootstrap=${JETON}`,
    hash: "#section",
  });
  assert.equal(r.jeton, JETON);
  assert.equal(r.propre, "/inscription?lang=fr#section");
  assert.ok(!r.propre?.includes(JETON));
});

test("sans jeton, rien n'est lu et rien n'est réécrit", () => {
  assert.deepEqual(lireLeLienDActivation({ pathname: "/", search: "?lang=fr", hash: "#x" }), {
    jeton: null,
    propre: null,
  });
});

test("un paramètre vide est retiré de l'adresse sans compter comme un jeton", () => {
  const r = lireLeLienDActivation({ pathname: "/", search: "", hash: "#bootstrap=" });
  assert.equal(r.jeton, null);
  assert.equal(r.propre, "/");
});
