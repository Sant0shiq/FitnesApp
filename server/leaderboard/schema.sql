-- Рейтинг FitLevel (Cloudflare D1). Только игровые цифры, без данных дневника.
CREATE TABLE IF NOT EXISTS players (
  id            TEXT PRIMARY KEY,          -- случайный UUID с телефона
  secret_hash   TEXT NOT NULL,             -- SHA-256 секрета из Связки ключей телефона
  nickname      TEXT NOT NULL,
  country       TEXT NOT NULL,             -- ISO 3166-1 alpha-2
  hero_id       TEXT NOT NULL,
  level         INTEGER NOT NULL,
  rank          TEXT NOT NULL,
  total_xp      INTEGER NOT NULL,
  quest_streak  INTEGER NOT NULL,
  week_key      TEXT NOT NULL,             -- понедельник недели по UTC, YYYY-MM-DD
  week_base_xp  INTEGER NOT NULL,          -- опыт на начало недели
  created_at    INTEGER NOT NULL,
  updated_at    INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS players_total ON players (total_xp DESC);
CREATE INDEX IF NOT EXISTS players_country_total ON players (country, total_xp DESC);
CREATE INDEX IF NOT EXISTS players_week ON players (week_key);
