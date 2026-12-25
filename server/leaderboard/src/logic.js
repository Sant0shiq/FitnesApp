// Чистая логика рейтинга: проверка входа, неделя, правила роста опыта. Без D1, чтобы проверять в node:test.

export const RANKS = [["E", 1], ["D", 10], ["C", 20], ["B", 30], ["A", 40], ["S", 50]];
export const LIMITS = {
  maxLevel: 300,
  maxTotalXP: 10_000_000,
  maxStreak: 3650,
  // Новый игрок может прийти с историей, но не бесконечной.
  maxInitialXP: 300_000,
  // Рост опыта между отправками: не больше этого на каждые прошедшие сутки (минимум одни).
  maxXPPerDay: 5_000,
  minSecondsBetweenUpdates: 60,
};

const ID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const NICK_RE = /^[\p{L}\p{N} _.\-]{3,20}$/u;
const COUNTRY_RE = /^[A-Z]{2}$/;
const HERO_RE = /^hero\d{1,2}$/;
const SECRET_RE = /^[0-9a-f]{64}$/;

export function rankOf(level) {
  let rank = "E";
  for (const [name, min] of RANKS) if (level >= min) rank = name;
  return rank;
}

export function isId(value) { return typeof value === "string" && ID_RE.test(value); }
export function isSecret(value) { return typeof value === "string" && SECRET_RE.test(value); }
export function isCountry(value) { return typeof value === "string" && COUNTRY_RE.test(value); }

const int = (v) => Number.isInteger(v);

/** Проверка тела PUT /v1/scores. Возвращает { score } или { error }. */
export function validateScore(body) {
  if (!body || typeof body !== "object") return { error: "body" };
  const nickname = typeof body.nickname === "string" ? body.nickname.trim().replace(/\s+/g, " ") : "";
  const score = {
    id: body.id,
    nickname,
    country: body.country,
    heroID: body.heroID,
    level: body.level,
    rank: body.rank,
    totalXP: body.totalXP,
    questStreak: body.questStreak,
  };
  if (!isId(score.id)) return { error: "id" };
  if (!NICK_RE.test(nickname)) return { error: "nickname" };
  if (!isCountry(score.country)) return { error: "country" };
  if (typeof score.heroID !== "string" || !HERO_RE.test(score.heroID)) return { error: "heroID" };
  if (!int(score.level) || score.level < 1 || score.level > LIMITS.maxLevel) return { error: "level" };
  if (score.rank !== rankOf(score.level)) return { error: "rank" };
  if (!int(score.totalXP) || score.totalXP < 0 || score.totalXP > LIMITS.maxTotalXP) return { error: "totalXP" };
  if (!int(score.questStreak) || score.questStreak < 0 || score.questStreak > LIMITS.maxStreak) return { error: "questStreak" };
  return { score };
}

/** Понедельник недели по UTC, YYYY-MM-DD. */
export function weekKey(nowMs) {
  const d = new Date(nowMs);
  const day = (d.getUTCDay() + 6) % 7; // пн = 0
  const monday = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate() - day));
  return monday.toISOString().slice(0, 10);
}

/**
 * Решает, принять ли новый результат, и считает поля недели.
 * existing — строка из базы или null. Возвращает { row } или { error, status }.
 */
export function nextRow(existing, score, nowSec) {
  const wk = weekKey(nowSec * 1000);
  if (!existing) {
    if (score.totalXP > LIMITS.maxInitialXP) return { error: "initial_xp", status: 422 };
    return { row: { ...score, weekKey: wk, weekBaseXP: score.totalXP, createdAt: nowSec, updatedAt: nowSec } };
  }
  const elapsed = nowSec - existing.updated_at;
  if (elapsed < LIMITS.minSecondsBetweenUpdates) return { error: "too_often", status: 429 };
  const days = Math.max(1, elapsed / 86400);
  if (score.totalXP - existing.total_xp > LIMITS.maxXPPerDay * days) return { error: "xp_jump", status: 422 };
  // Новая неделя: точкой отсчёта становится последний известный опыт прошлой недели.
  const weekBaseXP = existing.week_key === wk ? existing.week_base_xp : existing.total_xp;
  return { row: { ...score, weekKey: wk, weekBaseXP, createdAt: existing.created_at, updatedAt: nowSec } };
}

export async function sha256Hex(text) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
