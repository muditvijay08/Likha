// node --experimental-strip-types --test tests/unit/manglik.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { manglikText } from "../../src/lib/manglik.ts";

test("three states from the engine's reason", () => {
  assert.equal(manglikText(true, "Mars in house 8 from Lagna").label, "Manglik");
  assert.equal(manglikText(false, "Mars in house 7 from Lagna, cancelled: Jupiter with or aspecting Mars").label, "Manglik, cancelled");
  assert.equal(manglikText(false, "cancelled: Mars in Aries").label, "Manglik, cancelled");
  assert.match(manglikText(false, "cancelled: Mars in Aries").detail!, /Mars in Aries cancels it/);
  assert.equal(manglikText(false, null).label, "Not Manglik");
  assert.equal(manglikText(null).label, "–");
});

test("approximate birth time is said, never hidden", () => {
  assert.match(manglikText(false, null, true).detail!, /approximate/);
  assert.match(manglikText(true, "Mars in house 1 from Lagna", true).detail!, /approximate/);
});
