// node --experimental-strip-types --test tests/unit/errors.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { friendlyError } from "../../src/lib/api/errors.ts";

test("members never see database internals", () => {
  assert.equal(friendlyError('new row violates row-level security policy for table "likes"', "Liking"), "Liking didn't work just now. Please try again in a moment.");
  assert.equal(friendlyError("JWT expired", "Saving"), "Saving didn't work just now. Please try again in a moment.");
  assert.equal(friendlyError('duplicate key value violates unique constraint "x"', "Saving"), "Saving didn't work just now. Please try again in a moment.");
});
test("the server's own sentence shows without its code", () => {
  assert.equal(friendlyError("birth_details_locked: ask support for a correction", "Saving"), "Ask support for a correction.");
});
test("no connection says so", () => {
  assert.match(friendlyError("TypeError: Failed to fetch", "Loading"), /No connection/);
});
