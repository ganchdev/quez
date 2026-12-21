# Quez — notes for agents

Rails quiz app in **maintenance mode**: a Phoenix/Elixir rewrite is planned (see
`docs/REWRITE_NOTES.md`). Keep changes to bug fixes; no new features.

## Stack

Ruby 3.4 (`.ruby-version`), Rails 8.1 (released gem, `config.load_defaults 8.1`), SQLite,
Solid Queue/Cable/Cache, Hotwire with importmap, minitest 6 + mocha, RuboCop targeting Ruby 3.4.

## Setup

- Ruby comes from `.ruby-version` via mise. The harness shell PATH is fixed at session start,
  so plain `ruby`/`bundle` may point at another Ruby: prefix commands with `mise exec --`
  (e.g. `mise exec -- bin/rails test`).
- Install gems without rewriting the lockfile: `BUNDLE_FROZEN=true mise exec -- bundle install`
  (needed on a fresh Ruby install).
- `bin/setup --skip-server` prepares the databases. SQLite files live in `storage/`.
- Images need libvips (`brew install vips`; CI and the Dockerfile install it). Without it the app
  still boots, but image analysis and variants fail, and so does `QuestionTest`.

## Checks (all must be green)

```sh
mise exec -- bin/rails db:test:prepare test   # minitest, parallel
mise exec -- bin/rubocop
mise exec -- bin/brakeman --no-pager
mise exec -- bin/importmap audit
```

## How the game works

Quiz → `POST /quizzes/:id/play` creates a `Game` with one `GameQuestion` per question.
Players join via `/:key` (host-only page: `/games/:id/host`). The host `POST`s `start` /
`next_question`; each question is played by `PlayGameQuestionJob` (reading 5 s → answering
`duration` s → completed), broadcasting Turbo refreshes and a per-second timer.
Answers go through `GameQuestion#record_answer`; scoring runs when the question completes.
Scoring rules (v2 time-weighted vs legacy): `docs/SCORING.md`.

Invariants (keep them):
- Phase changes only via `GameQuestion#advance_phase!` and `Game#next_question!`: both are
  compare-and-set updates, so duplicate jobs or double clicks can't replay or skip a question.
- Scoring happens once, inside the `answering → completed` transition.
- Scoring branches on `games.scoring_version`; a game never switches versions (no backfill).
- One `GamePlayer` per (game, user) and one `PlayerAnswer` per (player, question): unique
  indexes and validations. `NO_ANSWER_ID = -1` marks "did not answer".
- Quiz/question/answer controllers scope everything to `current_user`; game host actions use
  `require_host`.
- SQLite: `with_lock` takes no row lock (`FOR UPDATE` is dropped), but Rails uses `IMMEDIATE`
  transactions, so write transactions are serialized. Rely on constraints and conditional
  updates, not on row locks. WAL, `synchronous=normal` and the busy timeout are Rails defaults
  (see `DEFAULT_PRAGMAS` in the adapter): don't add a pragma initializer.

## Tests

- `test/helpers/game_flow_helper.rb`: `build_quiz`, `build_game`, `right_answer`,
  `start_answering`, … Prefer it over the game fixtures (they reuse questions across games and
  have hard-coded ids).
- `set_current_user(user)` (`test/helpers/auth_helper.rb`) stubs authentication; call it again
  to switch users within a test.
- minitest 6 dropped `Object#stub` and `Minitest::Mock` (moved to the `minitest-mock` gem):
  stub with mocha (`stubs`, `expects`, `stub(...)`) only.
- Job tests: `PlayGameQuestionJob.any_instance.stubs(:sleep)` (or `expects(:sleep).times(n)` to
  assert the countdown length); never really sleep.
- Concurrency: `test/models/game_question_concurrency_test.rb` races real threads on separate
  connections (`use_transactional_tests = false`; Rails reloads fixtures afterwards). Assert
  outcomes only, never timings. Transactional tests share one connection across threads, so
  they can't show a real race.
- Turbo broadcasts: `require "turbo/broadcastable/test_helper"` and
  `include Turbo::Broadcastable::TestHelper`, then `assert_turbo_stream_broadcasts` /
  `capture_turbo_stream_broadcasts`.
- Integration tests run with `show_exceptions = :rescuable`: `RecordNotFound` becomes a 404, other
  errors raise.

## Gotchas

- Migrations: running one triggers annotaterb, whose current version rewrites every model,
  fixture and model-test header (adds `# Database name: primary`, reorders columns). Revert that
  churn (`git checkout -- app test`) unless you mean to re-annotate in its own commit.
- `db:schema:load` keeps existing `schema_migrations` rows, so a migration recorded as run before
  the load is skipped by `db:migrate`. Check `db:migrate:status` when regenerating `schema.rb`.
- `bin/rails app:update` overwrites app-specific config: never accept it wholesale.
  `active_storage:update` copies migrations the schema already has; delete those.
- image_processing 2.x has no backend dependencies; ruby-vips is explicit (`require: false`:
  Active Storage loads it on first use). Every environment uses the default `:vips` processor;
  mini_magick is not bundled (if it comes back, keep it >= 5.1 for Rails 8.1.4.1).
- The production image is built with `BUNDLE_WITHOUT=development:test`: runtime code must not
  depend on gems from those groups.

- `database.yml` pool comes from `RAILS_MAX_THREADS` (default 5). A Solid Queue worker needs
  threads + 2 connections (3 + 2 = 5): don't set `RAILS_MAX_THREADS` below 5 without raising
  the pool. More concurrent games need more job threads (`JOB_CONCURRENCY` adds processes of 3
  threads each), since each question holds one thread while it plays.
- The git stash is shared between worktrees; don't use bare `git stash`/`git stash pop`.
- `/:key` is a catch-all route at the end of `config/routes.rb`; unknown paths redirect home.
- Deleting a quiz or question is blocked while a game using it is in progress (lobby games that
  were never quit count as in progress).
