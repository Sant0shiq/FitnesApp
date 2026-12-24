import test from "node:test";
import assert from "node:assert/strict";
import { validateScore, nextRow, weekKey, rankOf, sha256Hex } from "../src/logic.js";

const good = {
  id: "6f1c2d3e-1111-4abc-8def-0123456789ab", nickname: "  Кай  Охотник ", country: "UZ",
  heroID: "hero2", level: 31, rank: "B", totalXP: 52000, questStreak: 9,
};

test("ранги совпадают с приложением", () => {
  assert.equal(rankOf(1), "E"); assert.equal(rankOf(9), "E"); assert.equal(rankOf(10), "D");
  assert.equal(rankOf(49), "A"); assert.equal(rankOf(50), "S"); assert.equal(rankOf(120), "S");
});

test("проверка результата", () => {
  const { score } = validateScore(good);
  assert.equal(score.nickname, "Кай Охотник");
  assert.equal(validateScore({ ...good, rank: "S" }).error, "rank");
  assert.equal(validateScore({ ...good, nickname: "<b>x</b>" }).error, "nickname");
  assert.equal(validateScore({ ...good, country: "uz" }).error, "country");
  assert.equal(validateScore({ ...good, id: "1" }).error, "id");
  assert.equal(validateScore({ ...good, totalXP: -1 }).error, "totalXP");
  assert.equal(validateScore({ ...good, heroID: "x" }).error, "heroID");
});

test("неделя с понедельника по UTC", () => {
  assert.equal(weekKey(Date.UTC(2026, 11, 24, 12)), "2026-12-21"); // чт
  assert.equal(weekKey(Date.UTC(2026, 11, 21, 0)), "2026-12-21");  // пн
  assert.equal(weekKey(Date.UTC(2026, 11, 27, 23)), "2026-12-21"); // вс
});

test("новый игрок и неделя", () => {
  const now = Date.UTC(2026, 11, 24) / 1000;
  const { row } = nextRow(null, validateScore(good).score, now);
  assert.equal(row.weekBaseXP, 52000);
  assert.equal(nextRow(null, { ...good, totalXP: 400000 }, now).status, 422);

  const existing = { total_xp: 52000, week_key: "2026-12-14", week_base_xp: 40000, updated_at: now - 86400, created_at: 1 };
  const moved = nextRow(existing, { ...good, totalXP: 52500 }, now).row;
  assert.equal(moved.weekKey, "2026-12-21");
  assert.equal(moved.weekBaseXP, 52000); // база — последний опыт прошлой недели
  const same = nextRow({ ...existing, week_key: "2026-12-21" }, { ...good, totalXP: 52500 }, now).row;
  assert.equal(same.weekBaseXP, 40000);
});

test("защита от накруток", () => {
  const now = 1_000_000;
  const existing = { total_xp: 1000, week_key: weekKey(now * 1000), week_base_xp: 0, updated_at: now - 30, created_at: 1 };
  assert.equal(nextRow(existing, { ...good, totalXP: 1100 }, now).status, 429);
  const later = { ...existing, updated_at: now - 3600 };
  assert.equal(nextRow(later, { ...good, totalXP: 7000 }, now).status, 422);
  assert.ok(nextRow(later, { ...good, totalXP: 5900 }, now).row);
  assert.ok(nextRow(later, { ...good, totalXP: 600 }, now).row); // штраф: опыт падает
});

test("хеш секрета", async () => {
  assert.equal(await sha256Hex("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
});
