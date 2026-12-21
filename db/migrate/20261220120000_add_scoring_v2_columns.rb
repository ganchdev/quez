# frozen_string_literal: true

# Scoring v2 (time-weighted points).
#
# games.scoring_version: existing games (and any created by code deployed before v2) get 1 =
# legacy from the column default; the Game model sets 2 = v2 on create. A game keeps the system
# it was created with, so a game under way at deploy is scored the old way throughout, and
# completed scores are never recomputed.
#
# player_answers.time_taken_ms: elapsed answering time in whole milliseconds (truncated).
# time_taken (whole seconds) is still written and read, so older rows stay readable.
class AddScoringV2Columns < ActiveRecord::Migration[8.1]

  def change
    add_column :games, :scoring_version, :integer, default: 1, null: false
    add_column :player_answers, :time_taken_ms, :integer
  end

end
