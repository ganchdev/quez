# frozen_string_literal: true

# == Schema Information
#
# Table name: player_answers
#
#  id               :integer          not null, primary key
#  correct          :boolean          not null
#  time_taken       :integer
#  time_taken_ms    :integer
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  answer_id        :integer          not null
#  game_player_id   :integer          not null
#  game_question_id :integer          not null
#
# Indexes
#
#  index_player_answers_on_answer_id                            (answer_id)
#  index_player_answers_on_game_player_id                       (game_player_id)
#  index_player_answers_on_game_player_id_and_game_question_id  (game_player_id,game_question_id) UNIQUE
#  index_player_answers_on_game_question_id                     (game_question_id)
#
require "test_helper"

class PlayerAnswerTest < ActiveSupport::TestCase

  def setup
    @player_answer = player_answers(:one)
  end

  # Associations
  test "should belong to an answer" do
    assert_respond_to @player_answer, :answer
    assert_not_nil @player_answer.answer
  end

  test "should belong to a game_player" do
    assert_respond_to @player_answer, :game_player
    assert_not_nil @player_answer.game_player
  end

  test "should belong to an game_question" do
    assert_respond_to @player_answer, :game_question
    assert_not_nil @player_answer.game_question
  end

  test "cannot be created after its question completed" do
    game = build_game
    game.next_question!
    game_question = game.current_question
    start_answering(game_question)
    game_question.completed!

    player_answer = player_for(game, users(:two)).player_answers.build(
      game_question: game_question, answer: right_answer(game_question), correct: true
    )

    assert_not player_answer.valid?
    assert_includes player_answer.errors[:base], "cannot set or change answer after question completed"
  end

  test "a no-answer record can be created after its question completed" do
    game = build_game
    game.next_question!
    game_question = game.current_question
    game_question.update_columns(current_phase: GameQuestion.current_phases[:completed])

    player_answer = player_for(game, users(:two)).player_answers.build(
      game_question: game_question, answer_id: PlayerAnswer::NO_ANSWER_ID, correct: false
    )

    assert player_answer.valid?
  end

  # Regression. Before the fix: no uniqueness validation or unique index on (game_player_id, game_question_id).
  # GamePlayerAnswersController uses find_or_initialize_by, so two concurrent submissions
  # (double click, two tabs) both insert. Duplicates break all_answered? and answers_count.
  test "a player can only have one answer per question" do
    game = build_game
    game.next_question!
    game_question = game.current_question
    start_answering(game_question)
    player = player_for(game, users(:two))
    player.player_answers.create!(game_question: game_question, answer: right_answer(game_question), correct: true)

    duplicate = player.player_answers.build(game_question: game_question, answer: wrong_answer(game_question),
                                            correct: false)

    assert_not duplicate.valid?, "a second answer for the same player and question was accepted"
  end

  # Regression (race). Before the fix: the "completed" check reads the in-memory game question the controller
  # loaded. If the job completes (and scores) the question between that load and the save,
  # the late answer is still saved: it is never scored, and the no-answer row the job just
  # created stays next to it.
  test "a late answer is rejected even if the question was loaded before it completed" do
    game = build_game
    game.next_question!
    game_question = game.current_question
    start_answering(game_question)
    loaded_by_controller = GameQuestion.find(game_question.id)

    game_question.completed! # the job finishes the question meanwhile

    late = player_for(game, users(:two)).player_answers.build(
      game_question: loaded_by_controller, answer: right_answer(game_question), correct: true
    )

    assert_not late.valid?, "an answer was accepted after the question completed"
  end

end
