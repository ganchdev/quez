# Scoring

Games created since scoring v2 was deployed use **v2**. Older games use the **legacy** rules
(see [Versions](#versions)).

## v2 rule

- Weight = `question.points` (1–10, default 1). Max = 1000 × weight.
- A wrong or missing answer scores 0.
- A correct answer received less than 0.5 s after answering started scores the max.
- Any later correct answer scores `round(max × (1 − 0.5 × elapsed / duration))`, where
  `duration` = `question.duration` in seconds. Only the final value is rounded (half away from zero).
- So each correct answer scores between 500 × weight and 1000 × weight. A game's total is the
  sum over its questions: 10 weight-1 questions give up to 10,000.

Weight 1, 20 s question:

| Elapsed | Points |
|---|---|
| 0.4 s | 1000 |
| 0.5 s | 988 |
| 5 s | 875 |
| 10 s | 750 |
| 20 s | 500 (still accepted) |
| over 20 s | rejected |

At weight 2, an answer exactly halfway through the question scores 1500, whatever the duration
or streak.

## Timing

- Elapsed time runs on the server, from `GameQuestion#started_at` (set when answering starts, so
  reading time isn't counted) to when the answer request arrived. `GamePlayerAnswersController`
  records that time before anything else runs. Network latency counts against the player.
- Stored on `player_answers`: `time_taken_ms` (milliseconds, rounded down) and the legacy
  `time_taken` (whole seconds, still written; the scoreboard shows it).
- The deadline is `started_at + duration`, and an answer received exactly at the deadline is
  accepted. Later answers are rejected (422, "The time to answer this question is up"), even if
  the completion job runs late and the question is still `answering`. Answers received before
  `started_at` are rejected too.
- A player can change their answer while the question is open, and the last accepted answer is
  scored using its own arrival time. A rejected late edit leaves the earlier answer, its
  correctness and its timings unchanged.

## Streak

`game_players.current_streak` goes up by 1 for each correct answer and resets to 0 on a wrong or
missing one. In v2 the streak is display-only and adds no bonus.

## Versions

`games.scoring_version`: `legacy` (1) or `v2` (2). The database default is legacy and the `Game`
model defaults to v2, so:

- Games that existed when the migration ran are legacy.
- Games created by old code during a rolling deploy are also legacy, which matches the code that
  scores them.
- Games created by the new code are v2.

Scoring branches on this column and a game never switches version. Completed scores were not
backfilled or recomputed.

Legacy scoring (`GamePlayer#award_points!`, unchanged) gives each correct answer:

- the question's points,
- plus a streak bonus of `round(points × streak × 0.25)` when the streak is 2 or more,
- plus a speed bonus based on whole seconds: 0–2 s → 3, 3–4 s → 2, 5–6 s → 1, otherwise 0.

Legacy games have no deadline check: answers count until the question completes.

Rolling-deploy caveat: if old and new workers overlap, an old worker may complete a v2 game's
question and score it with the legacy formula. A Recreate rollout or a single replica avoids this.
A v2 answer without `time_taken_ms` is scored from `time_taken × 1000`.

## Code

- `GameQuestion#record_answer`: acceptance, deadline check, `time_taken_ms` / `time_taken`
- `GameQuestion#time_weighted_points`: the v2 formula
- `GameQuestion#reward_players`: runs once, inside `advance_phase!` (`answering → completed`), and branches on the version
- `GamePlayer#add_points!`: v2 atomic increment of points and streak
- `GamePlayer#award_points!`: legacy formula
- `Question#max_points`, `Question::MAX_POINTS_PER_WEIGHT`: also used by the question form and page
