# frozen_string_literal: true

# One player per user per game, and one answer per player per question.
#
# Existing duplicates (from concurrent joins or double-submitted answers) are removed first,
# keeping the earliest row (lowest id) of each group:
#   1. answers of duplicate game players (they belong to the copy that is deleted),
#   2. the duplicate game players,
#   3. duplicate answers of the same player to the same question.
#
# The data cleanup is irreversible: rolling back only drops the indexes; deleted rows are
# not restored.
class AddUniqueIndexesToGamePlayersAndPlayerAnswers < ActiveRecord::Migration[8.1]

  def up
    duplicate_game_players = <<~SQL.squish
      SELECT id FROM game_players
      WHERE id NOT IN (SELECT MIN(id) FROM game_players GROUP BY game_id, user_id)
    SQL

    execute "DELETE FROM player_answers WHERE game_player_id IN (#{duplicate_game_players})"
    execute "DELETE FROM game_players WHERE id IN (#{duplicate_game_players})"
    execute <<~SQL.squish
      DELETE FROM player_answers
      WHERE id NOT IN (SELECT MIN(id) FROM player_answers GROUP BY game_player_id, game_question_id)
    SQL

    add_index :game_players, [:game_id, :user_id], unique: true
    add_index :player_answers, [:game_player_id, :game_question_id], unique: true
  end

  def down
    remove_index :player_answers, [:game_player_id, :game_question_id]
    remove_index :game_players, [:game_id, :user_id]
  end

end
