// Cloudflare Worker: рейтинг FitLevel поверх D1.
// PUT    /v1/scores               — свой результат (Authorization: Bearer <секрет>)
// GET    /v1/leaderboard?period=week|all&country=UZ&me=<id> — топ-100 и своё место
// DELETE /v1/players/<id>         — удалить себя (тот же секрет)
import { validateScore, nextRow, weekKey, isId, isSecret, isCountry, sha256Hex } from "./logic.js";

const TOP = 100;

const json = (data, status = 200, extra = {}) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", ...extra },
  });

function bearer(request) {
  const value = request.headers.get("authorization") || "";
  const secret = value.startsWith("Bearer ") ? value.slice(7).trim() : "";
  return isSecret(secret) ? secret : null;
}

function toEntry(row, place) {
  return {
    place,
    id: row.id,
    nickname: row.nickname,
    country: row.country,
    heroID: row.hero_id,
    level: row.level,
    rank: row.rank,
    totalXP: row.total_xp,
    weekXP: row.week_xp,
    questStreak: row.quest_streak,
  };
}

async function putScore(request, env) {
  const secret = bearer(request);
  if (!secret) return json({ error: "auth" }, 401);
  let body;
  try { body = await request.json(); } catch { return json({ error: "json" }, 400); }
  const { score, error } = validateScore(body);
  if (error) return json({ error }, 400);

  const hash = await sha256Hex(secret);
  const existing = await env.DB.prepare("SELECT * FROM players WHERE id = ?").bind(score.id).first();
  if (existing && existing.secret_hash !== hash) return json({ error: "auth" }, 403);

  const now = Math.floor(Date.now() / 1000);
  const next = nextRow(existing, score, now);
  if (next.error) return json({ error: next.error }, next.status);
  const r = next.row;
  await env.DB.prepare(
    `INSERT INTO players (id, secret_hash, nickname, country, hero_id, level, rank, total_xp, quest_streak,
                          week_key, week_base_xp, created_at, updated_at)
     VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13)
     ON CONFLICT(id) DO UPDATE SET nickname = ?3, country = ?4, hero_id = ?5, level = ?6, rank = ?7,
       total_xp = ?8, quest_streak = ?9, week_key = ?10, week_base_xp = ?11, updated_at = ?13`
  ).bind(r.id, hash, r.nickname, r.country, r.heroID, r.level, r.rank, r.totalXP, r.questStreak,
         r.weekKey, r.weekBaseXP, r.createdAt, r.updatedAt).run();
  return json({ ok: true });
}

async function getBoard(url, env) {
  const period = url.searchParams.get("period") === "all" ? "all" : "week";
  const country = url.searchParams.get("country");
  const me = url.searchParams.get("me");
  if (country !== null && !isCountry(country)) return json({ error: "country" }, 400);

  const wk = weekKey(Date.now());
  const where = [];
  const args = [];
  if (period === "week") { where.push("week_key = ?"); args.push(wk); }
  if (country) { where.push("country = ?"); args.push(country); }
  const whereSql = where.length ? `WHERE ${where.join(" AND ")}` : "";
  const scoreSql = period === "week" ? "(total_xp - week_base_xp)" : "total_xp";

  const top = await env.DB.prepare(
    `SELECT *, (total_xp - week_base_xp) AS week_xp FROM players ${whereSql}
     ORDER BY ${scoreSql} DESC, updated_at ASC LIMIT ${TOP}`
  ).bind(...args).all();
  const totalRow = await env.DB.prepare(`SELECT COUNT(*) AS n FROM players ${whereSql}`).bind(...args).first();

  const rows = top.results || [];
  // Одинаковый опыт — одинаковое место.
  const entries = [];
  rows.forEach((row, i) => {
    const value = period === "week" ? row.week_xp : row.total_xp;
    const prev = entries[i - 1];
    const prevValue = prev ? (period === "week" ? prev.weekXP : prev.totalXP) : null;
    entries.push(toEntry(row, prev && prevValue === value ? prev.place : i + 1));
  });

  let mine = null;
  if (me && isId(me) && !entries.some((e) => e.id === me)) {
    const row = await env.DB.prepare(
      `SELECT *, (total_xp - week_base_xp) AS week_xp FROM players ${whereSql ? whereSql + " AND" : "WHERE"} id = ?`
    ).bind(...args, me).first();
    if (row) {
      const value = period === "week" ? row.week_xp : row.total_xp;
      const above = await env.DB.prepare(
        `SELECT COUNT(*) AS n FROM players ${whereSql ? whereSql + " AND" : "WHERE"} ${scoreSql} > ?`
      ).bind(...args, value).first();
      mine = toEntry(row, (above?.n || 0) + 1);
    }
  }
  return json({ entries, me: mine, total: totalRow?.n || 0 }, 200, { "cache-control": "public, max-age=30" });
}

async function deletePlayer(id, request, env) {
  const secret = bearer(request);
  if (!secret || !isId(id)) return json({ error: "auth" }, 401);
  const hash = await sha256Hex(secret);
  const res = await env.DB.prepare("DELETE FROM players WHERE id = ? AND secret_hash = ?").bind(id, hash).run();
  // Нет такой строки — тоже успех: игрока в таблице нет.
  return json({ ok: true, deleted: res.meta?.changes || 0 });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    try {
      if (url.pathname === "/v1/scores" && request.method === "PUT") return await putScore(request, env);
      if (url.pathname === "/v1/leaderboard" && request.method === "GET") return await getBoard(url, env);
      const del = url.pathname.match(/^\/v1\/players\/([^/]+)$/);
      if (del && request.method === "DELETE") return await deletePlayer(del[1], request, env);
      return json({ error: "not_found" }, 404);
    } catch (e) {
      return json({ error: "server" }, 500);
    }
  },
};
