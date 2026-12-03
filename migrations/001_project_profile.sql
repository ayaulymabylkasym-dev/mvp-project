-- Жоба паспорты: админ панеліндегі /admin/project беті үшін.
-- Бір ғана жол сақталады (id = 1). Қайта іске қосуға болады (IF NOT EXISTS).
-- Primary-де орындалады, standby-ға репликация арқылы өзі көшеді.

CREATE TABLE IF NOT EXISTS project_profile (
  id               SMALLINT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  project_name     VARCHAR(120) NOT NULL,
  slogan           VARCHAR(200) NOT NULL DEFAULT '',
  problem_solution TEXT         NOT NULL,
  target_audience  TEXT         NOT NULL,
  market_analysis  TEXT         NOT NULL,
  competitors      JSONB        NOT NULL DEFAULT '[]'::jsonb,
  tam_usd          NUMERIC(16,0) NOT NULL CHECK (tam_usd >= 0),
  sam_usd          NUMERIC(16,0) NOT NULL CHECK (sam_usd >= 0),
  som_usd          NUMERIC(16,0) NOT NULL CHECK (som_usd >= 0),
  sizing_notes     TEXT         NOT NULL,
  mvp_decision     VARCHAR(10)  NOT NULL CHECK (mvp_decision IN ('build', 'pivot', 'stop')),
  mvp_metric       TEXT         NOT NULL,
  mvp_conclusion   TEXT         NOT NULL,
  updated_by       BIGINT REFERENCES users(id) ON DELETE SET NULL,
  updated_at       TIMESTAMPTZ  NOT NULL DEFAULT now()
);