// Сквозная проверка воркера на SQLite из Node (node:sqlite) вместо D1.
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import worker from "../src/index.js";

function fakeD1() {
  const db = new DatabaseSync(":memory:");
  db.exec(readFileSync(new URL("../schema.sql", import.meta.url), "utf8"));
  const stmt = (sql, args = []) => ({
    bind: (...a) => stmt(sql, a),
    first: async () => db.prepare(sql).get(...args) ?? null,
    all: async () => ({ results: db.prepare(sql).all(...args) }),
    run: async () => { const r = db.prepare(sql).run(...args); return { meta: { changes: Number(r.changes) } }; },
  });
  return { prepare: (sql) => stmt(sql), raw: db };
}

const S1 = "a".repeat(64), S2 = "b".repeat(64);
const id = (n) => `00000000-0000-4000-8000-00000000000${n}`;
const score = (n, xp, country = "UZ", level = 5) => ({
  id: id(n), nickname: `Player${n}`, country, heroID: "hero1", level, rank: level >= 10 ? "D" : "E", totalXP: xp, questStreak: 1,
});
const call = (env, method, path, body, secret) => worker.fetch(new Request(`https://x.dev${path}`, {
  method, body: body ? JSON.stringify(body) : undefined,
  headers: secret ? { authorization: `Bearer ${secret}` } : {},
}), env);

test("отправка, таблица, страна, удаление", async () => {
  const env = { DB: fakeD1() };
  assert.equal((await call(env, "PUT", "/v1/scores", score(1, 100))).status, 401);
  assert.equal((await call(env, "PUT", "/v1/scores", score(1, 100), S1)).status, 200);
  assert.equal((await call(env, "PUT", "/v1/scores", score(2, 300, "KZ"), S2)).status, 200);
  // Чужой секрет не может переписать строку.
  assert.equal((await call(env, "PUT", "/v1/scores", score(1, 999), S2)).status, 403);
  // Слишком часто.
  assert.equal((await call(env, "PUT", "/v1/scores", score(1, 120), S1)).status, 429);

  let page = await (await call(env, "GET", "/v1/leaderboard?period=all")).json();
  assert.deepEqual(page.entries.map((e) => [e.place, e.nickname]), [[1, "Player2"], [2, "Player1"]]);
  assert.equal(page.total, 2);

  page = await (await call(env, "GET", "/v1/leaderboard?period=week&country=UZ")).json();
  assert.deepEqual(page.entries.map((e) => [e.nickname, e.weekXP]), [["Player1", 0]]);

  // Рост за неделю: сдвигаем время обновления назад и шлём новый опыт.
  env.DB.raw.exec("UPDATE players SET updated_at = updated_at - 3600");
  assert.equal((await call(env, "PUT", "/v1/scores", score(1, 400), S1)).status, 200);
  page = await (await call(env, "GET", "/v1/leaderboard?period=week")).json();
  assert.deepEqual(page.entries.map((e) => [e.place, e.nickname, e.weekXP]), [[1, "Player1", 300], [2, "Player2", 0]]);

  page = await (await call(env, "GET", `/v1/leaderboard?period=all&country=KZ&me=${id(1)}`)).json();
  assert.equal(page.me, null); // в Казахстане его нет

  assert.equal((await call(env, "DELETE", `/v1/players/${id(1)}`, null, S2)).status, 200);
  assert.equal((await (await call(env, "GET", "/v1/leaderboard?period=all")).json()).total, 2); // чужой секрет не удалил
  assert.equal((await call(env, "DELETE", `/v1/players/${id(1)}`, null, S1)).status, 200);
  assert.equal((await (await call(env, "GET", "/v1/leaderboard?period=all")).json()).total, 1);
  assert.equal((await call(env, "GET", "/v1/leaderboard?country=uzb")).status, 400);
});

test("своё место за пределами сотни", async () => {
  const env = { DB: fakeD1() };
  const now = Math.floor(Date.now() / 1000);
  const ins = env.DB.raw.prepare(`INSERT INTO players VALUES (?, 'h', ?, 'UZ', 'hero1', 5, 'E', ?, 0, '2000-01-03', 0, ?, ?)`);
  for (let i = 0; i < 120; i++) ins.run(`00000000-0000-4000-8000-${String(i).padStart(12, "0")}`, `P${i}`, 1000 + i, now, now);
  const me = "00000000-0000-4000-8000-000000000005";
  const page = await (await call(env, "GET", `/v1/leaderboard?period=all&me=${me}`)).json();
  assert.equal(page.entries.length, 100);
  assert.equal(page.me.place, 115);
  assert.equal(page.total, 120);
});
