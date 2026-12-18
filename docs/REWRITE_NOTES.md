# Notes for the Phoenix/Elixir rewrite

Collected while auditing and fixing the Rails app (Dec 2026). Short on purpose.

## Game engine

- **Timer loop in a job → one GenServer per running game.** `PlayGameQuestionJob` sleeps
  through a whole question (up to 105 s), holding a Solid Queue thread: with 3 threads only 3
  questions can run at once across all games, and a worker restart replays the job. Use
  `Process.send_after` ticks in a supervised process; persist at phase boundaries only.
- **Broadcast deadlines, not ticks.** Send `answering_ends_at` once and let clients count
  down, instead of a message per second per game (sleep drift, channel load).
- **Explicit state machine** for game (lobby → playing → ended) and question (idle → reading →
  answering → completed). Most bugs found came from transitions spread across controller,
  model callbacks and the job (replayed/skipped questions, answers outside the answering phase).
- **Scoring is an idempotent step** recorded once per question (unique constraint), computed
  from the answers table, not a save-callback side effect.

## Data

- Constraints in the database: unique (game, user), unique (player, question), foreign keys
  everywhere (the Rails schema has almost none). Make `answer_id` nullable instead of the
  `NO_ANSWER_ID = -1` sentinel, which would violate an FK.
- Game snapshots: a live game references the quiz's questions directly; editing the quiz during
  a game changes it (deletes are now blocked). Copy question/answer data into the game, or
  version quizzes.
- **SQLite concurrency** (row locks are no-ops; writes are serialized by `IMMEDIATE`
  transactions; separate SQLite files for queue/cable/cache) is tracked in issues.md and
  **being assessed separately**. If the rewrite keeps SQLite (`ecto_sqlite3`), funnel game
  writes through the game process.

## Realtime and authorization

- Lobby via Phoenix Presence; joining is an explicit action, not a side effect of `GET`. The
  Rails app re-renders everything with Turbo morph refreshes; each page load used to
  re-broadcast the player list to everyone (O(N²) per refresh; now only on actual joins, but
  every phase change still makes every client re-fetch the page).
- One policy module for "host of this game" / "player of this game". Game ids are sequential;
  only the invite key may grant access.

## Deferred from the Rails audit (not fixed there)

- **B11**: thread-per-question ceiling and replay on worker restart (above).
- **B13**: refresh-driven re-rendering cost (above); partially mitigated.
- **B15**: `with_lock` is a no-op lock on SQLite; correctness relies on SQLite serializing
  writes, conditional updates and unique indexes.
