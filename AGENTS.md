# Quez — notes for agents

Rails quiz app in **maintenance mode**: a Phoenix/Elixir rewrite is planned (see
`docs/REWRITE_NOTES.md`). Keep changes to bug fixes; no new features.

## Setup

- Ruby version comes from `.ruby-version` via mise. The harness shell PATH is fixed at session
  start, so after `.ruby-version` changes plain `ruby`/`bundle` still point at the old Ruby:
  use `mise exec -- <cmd>`.
- Install gems without rewriting the lockfile: `BUNDLE_FROZEN=true bundle install`
  (needed on a fresh Ruby install, e.g. when a git-pinned gem checkout is missing).
- `bin/setup --skip-server` prepares the databases. SQLite files live in `storage/`.

## Checks (all must be green)

```sh
bin/rails db:test:prepare test   # minitest, parallel
bin/rubocop
bundle exec brakeman --no-pager  # bin/brakeman adds --ensure-latest, which fails whenever
                                 # a newer brakeman is released, not because of the app
```

## How the game works

Quiz → `POST /quizzes/:id/play` creates a `Game` with one `GameQuestion` per question.
Players join via `/:key` (host-only page: `/games/:id/host`). The host `POST`s `start` /
`next_question`; each question is played by `PlayGameQuestionJob` (reading 5 s → answering
`duration` s → completed), broadcasting Turbo refreshes and a per-second timer.
Answers go through `GameQuestion#record_answer`; scoring runs when the question completes.

Invariants (keep them):
- Phase changes only via `GameQuestion#advance_phase!` and `Game#next_question!`: both are
  compare-and-set updates, so duplicate jobs or double clicks can't replay or skip a question.
- Scoring happens once, inside the `answering → completed` transition.
- One `GamePlayer` per (game, user) and one `PlayerAnswer` per (player, question): unique
  indexes and validations. `NO_ANSWER_ID = -1` marks "did not answer".
- Quiz/question/answer controllers scope everything to `current_user`; game host actions use
  `require_host`.
- SQLite: `with_lock` takes no row lock (`FOR UPDATE` is dropped), but Rails uses `IMMEDIATE`
  transactions, so write transactions are serialized. Rely on constraints and conditional
  updates, not on row locks.

## Tests

- `test/helpers/game_flow_helper.rb`: `build_quiz`, `build_game`, `right_answer`,
  `start_answering`, … Prefer it over the game fixtures (they reuse questions across games and
  have hard-coded ids).
- `set_current_user(user)` (`test/helpers/auth_helper.rb`) stubs authentication; call it again
  to switch users within a test.
- Job tests: `PlayGameQuestionJob.any_instance.stubs(:sleep)` (or `expects(:sleep).times(n)` to
  assert the countdown length); never really sleep.
- Turbo broadcasts: `require "turbo/broadcastable/test_helper"` and
  `include Turbo::Broadcastable::TestHelper`, then `assert_turbo_stream_broadcasts` /
  `capture_turbo_stream_broadcasts`.
- Integration tests run with `show_exceptions = :rescuable`: `RecordNotFound` becomes a 404, other
  errors raise.

## Gotchas

- The git stash is shared between worktrees; don't use bare `git stash`/`git stash pop`.
- `/:key` is a catch-all route at the end of `config/routes.rb`; unknown paths redirect home.
- Deleting a quiz or question is blocked while a game using it is in progress (lobby games that
  were never quit count as in progress).
