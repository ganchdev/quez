# frozen_string_literal: true

# == Schema Information
#
# Table name: game_questions
#
#  id            :integer          not null, primary key
#  current_phase :integer          default("idle"), not null
#  started_at    :datetime
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  game_id       :integer          not null
#  question_id   :integer          not null
#
# Indexes
#
#  index_game_questions_on_game_id      (game_id)
#  index_game_questions_on_question_id  (question_id)
#
require "test_helper"

class GameQuestionTest < ActiveSupport::TestCase

  def setup
    @game_question = game_questions(:one)
  end

  # Associations
  test "should belong to a game" do
    assert_respond_to @game_question, :game
    assert_not_nil @game_question.game
  end

  test "should belong to a question" do
    assert_respond_to @game_question, :question
    assert_not_nil @game_question.question
  end

  test "should have many player answers" do
    assert_respond_to @game_question, :player_answers
    assert @game_question.player_answers.is_a?(ActiveRecord::Associations::CollectionProxy)
  end

  test "should destroy dependent player answers" do
    player_answers(:one)
    assert_difference("PlayerAnswer.count", -1) do
      @game_question.destroy
    end
  end

  # Enums
  test "current_phase should have valid enum values" do
    assert_includes GameQuestion.current_phases.keys, "idle"
    assert_includes GameQuestion.current_phases.keys, "reading"
    assert_includes GameQuestion.current_phases.keys, "answering"
    assert_includes GameQuestion.current_phases.keys, "completed"
  end

  test "current_phase should default to idle" do
    new_game_question = GameQuestion.new(game: games(:one), question: questions(:one))
    assert_equal "idle", new_game_question.current_phase
  end

  # Phase transitions (compare-and-set)
  test "advance_phase! walks idle, reading, answering and completed" do
    assert @game_question.advance_phase!(from: :idle)
    assert_predicate @game_question, :reading?
    assert @game_question.advance_phase!(from: :reading)
    assert_predicate @game_question, :answering?
    assert @game_question.advance_phase!(from: :answering)
    assert_predicate @game_question.reload, :completed?
  end

  test "advance_phase! sets started_at when answering starts and keeps it when completing" do
    @game_question.update!(current_phase: :reading)

    freeze_time do
      @game_question.advance_phase!(from: :reading)
      assert_equal Time.current, @game_question.started_at

      travel 10.seconds
      @game_question.advance_phase!(from: :answering)
      assert_equal 10.seconds.ago, @game_question.reload.started_at
    end
  end

  test "advance_phase! leaves started_at alone outside answering" do
    @game_question.advance_phase!(from: :idle)

    assert_nil @game_question.started_at
  end

  test "advance_phase! does nothing when the question is not in the expected phase" do
    @game_question.update!(current_phase: :answering)

    assert_not @game_question.advance_phase!(from: :idle)
    assert_predicate @game_question.reload, :answering?
  end

  test "advance_phase! does nothing for a stale copy another process already moved" do
    stale = GameQuestion.find(@game_question.id)
    @game_question.advance_phase!(from: :idle)

    assert_not stale.advance_phase!(from: :idle)
    assert_predicate @game_question.reload, :reading?
  end

  test "advance_phase! has no phase after completed" do
    assert_raises(KeyError) { @game_question.advance_phase!(from: :completed) }
  end

  # Methods
  test "answers_count should return correct counts" do
    player_answer = player_answers(:one)
    counts = @game_question.answers_count

    assert counts.is_a?(Hash)
    assert_equal 1, counts[player_answer.answer_id]
  end

  test "completing awards points to correct answers and resets streaks for incorrect or no answers" do
    @game_question.update!(current_phase: :answering)

    @player1 = game_players(:one)   # answered correctly (fixture player_answers(:one))
    @player2 = game_players(:two)   # answered another question only
    @player3 = game_players(:three) # did not answer

    GamePlayer.any_instance.stubs(:streak_length).returns(4)

    @game_question.advance_phase!(from: :answering)

    assert_equal 4, @player1.reload.current_streak
    assert_equal 0, @player2.reload.current_streak
    assert_equal 0, @player3.reload.current_streak
  end

  # Scoring, end to end through the completed transition (no stubs)

  def answer_and_complete(game, game_question, answers)
    start_answering(game_question)
    answers.each do |user, (answer, time_taken)|
      player_for(game, user).player_answers.create!(
        game_question: game_question, answer: answer, correct: answer.correct, time_taken: time_taken
      )
    end
    game_question.advance_phase!(from: :answering)
  end

  test "legacy: completing a question scores question points plus speed bonus and resets streaks" do
    game = build_game(points: 4, scoring_version: :legacy)
    first = game.game_questions.order(:id).first

    answer_and_complete(game, first, users(:two) => [right_answer(first), 5], users(:three) => [wrong_answer(first), 1])

    two = player_for(game, users(:two))
    three = player_for(game, users(:three))
    assert_equal 5, two.points, "4 points + 1 speed bonus (answered in 4-6s)"
    assert_equal 1, two.current_streak
    assert_equal 0, three.points
    assert_equal 0, three.current_streak
  end

  test "legacy: consecutive correct answers earn a streak bonus" do
    game = build_game(points: 4, players: [users(:two)], scoring_version: :legacy)
    first, second = game.game_questions.order(:id).to_a

    answer_and_complete(game, first, users(:two) => [right_answer(first), 20])
    travel 1.second
    answer_and_complete(game, second, users(:two) => [right_answer(second), 20])

    player = player_for(game, users(:two))
    # 4 for the first; 4 + streak bonus (4 * 2 * 0.25 = 2) for the second
    assert_equal 10, player.points
    assert_equal 2, player.current_streak
  end

  test "legacy: a missed question breaks the streak" do
    game = build_game(points: 4, players: [users(:two), users(:three)], scoring_version: :legacy)
    first, second = game.game_questions.order(:id).to_a

    answer_and_complete(game, first, users(:two) => [right_answer(first), 20])
    travel 1.second
    answer_and_complete(game, second, users(:three) => [right_answer(second), 20])

    player = player_for(game, users(:two))
    assert_equal 4, player.points
    assert_equal 0, player.current_streak
    assert_equal PlayerAnswer::NO_ANSWER_ID, player.find_answer_for(second).answer_id
  end

  test "all_answered? is true only once every player answered" do
    game = build_game
    game_question = game.game_questions.order(:id).first
    start_answering(game_question)

    player_for(game, users(:two)).player_answers.create!(game_question: game_question,
                                                         answer: right_answer(game_question), correct: true)
    assert_not game_question.all_answered?

    player_for(game, users(:three)).player_answers.create!(game_question: game_question,
                                                           answer: right_answer(game_question), correct: true)
    assert game_question.all_answered?
  end

  # Regression. Before the fix: all_answered? compares the number of answer rows with the number of players.
  # A player who answered and then quit leaves their answer behind (GamePlayer has no
  # dependent: on player_answers), so the count matches while someone is still thinking and
  # the job cuts the countdown to 5 seconds.
  test "all_answered? ignores answers of players who quit" do
    game = build_game(players: [users(:two), users(:three), users(:one)])
    game_question = game.game_questions.order(:id).first
    start_answering(game_question)

    [users(:two), users(:three)].each do |user|
      player_for(game, user).player_answers.create!(game_question: game_question, answer: right_answer(game_question),
                                                    correct: true)
    end
    player_for(game, users(:three)).destroy! # quits after answering; users(:one) has not answered

    assert_not game_question.all_answered?, "reported everyone answered while a player has not"
  end

end
