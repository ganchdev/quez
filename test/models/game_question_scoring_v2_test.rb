# frozen_string_literal: true

require "test_helper"

# Scoring v2: max = 1000 x weight; a correct answer inside half a second scores max, later ones
# round(max x (1 - 0.5 x elapsed / duration)); elapsed counts from the start of answering.
# Answers are recorded with an explicit receipt time (at:), so nothing sleeps or races the clock.
class GameQuestionScoringV2Test < ActiveSupport::TestCase

  START = Time.zone.parse("2026-12-20 12:00:00")

  def setup_game(points: 1, duration: 20, players: [users(:two)], scoring_version: :v2)
    @game = build_game(points: points, duration: duration, players: players, scoring_version: scoring_version)
    @game_question = @game.next_question!
    start_answering(@game_question, started_at: START)
    @player = player_for(@game, users(:two))
  end

  def answer(answer, after:, player: @player, game_question: @game_question)
    game_question.record_answer(player, answer, at: START + after)
  end

  def complete(game_question = @game_question)
    assert game_question.advance_phase!(from: :answering)
  end

  # Acceptance, weight 1, 20 s

  {
    Rational(4, 10) => 1000,
    Rational(1, 2) => 988,
    5 => 875,
    10 => 750,
    20 => 500 # elapsed == duration is still open
  }.each do |elapsed, expected|
    test "weight 1, 20 s: a correct answer after #{elapsed.to_f} s scores #{expected}" do
      setup_game
      assert_empty answer(right_answer(@game_question), after: elapsed).errors

      complete

      assert_equal expected, @player.reload.points
      assert_equal 1, @player.current_streak
    end
  end

  test "stores the elapsed time in milliseconds and keeps whole seconds in time_taken" do
    setup_game
    answer(right_answer(@game_question), after: Rational(5678, 1000))

    player_answer = @player.find_answer_for(@game_question)
    assert_equal 5678, player_answer.time_taken_ms
    assert_equal 6, player_answer.time_taken
  end

  test "a first answer received after the deadline is rejected and scores nothing" do
    setup_game
    late = answer(right_answer(@game_question), after: Rational(20_001, 1000))

    assert_equal [GameQuestion::DEADLINE_ERROR], late.errors[:base]
    assert_nil @player.find_answer_for(@game_question)

    complete

    assert_equal 0, @player.reload.points
    assert_equal PlayerAnswer::NO_ANSWER_ID, @player.find_answer_for(@game_question).answer_id
  end

  test "an answer received before answering started is rejected" do
    setup_game
    early = answer(right_answer(@game_question), after: -1)

    assert_not_empty early.errors
    assert_nil @player.find_answer_for(@game_question)
  end

  # Weight 2

  [10, 40].each do |duration|
    test "weight 2 halfway through a #{duration} s question scores 1500" do
      setup_game(points: 2, duration: duration)
      answer(right_answer(@game_question), after: Rational(duration, 2))

      complete

      assert_equal 1500, @player.reload.points
    end
  end

  test "weight 2 halfway scores 1500 with an existing streak, and the streak grows" do
    setup_game(points: 2, duration: 20)
    @player.update!(current_streak: 3)
    answer(right_answer(@game_question), after: 10)

    complete

    assert_equal 1500, @player.reload.points
    assert_equal 4, @player.current_streak
  end

  # Changed answers

  test "a changed answer is scored with its own receipt time" do
    setup_game
    answer(wrong_answer(@game_question), after: 1)
    answer(right_answer(@game_question), after: 10)

    complete

    assert_equal 750, @player.reload.points
    assert_equal 10_000, @player.find_answer_for(@game_question).time_taken_ms
  end

  test "changing a right answer to a wrong one scores nothing" do
    setup_game
    answer(right_answer(@game_question), after: 1)
    answer(wrong_answer(@game_question), after: 2)

    complete

    assert_equal 0, @player.reload.points
    assert_equal 0, @player.current_streak
  end

  test "a late edit is rejected and the earlier answer stays as it was" do
    setup_game
    answer(right_answer(@game_question), after: 5)
    before = @player.find_answer_for(@game_question).attributes

    late = answer(wrong_answer(@game_question), after: Rational(41, 2))

    assert_equal [GameQuestion::DEADLINE_ERROR], late.errors[:base]
    assert_equal before, @player.find_answer_for(@game_question).reload.attributes

    complete

    assert_equal 875, @player.reload.points
  end

  test "a late answer is rejected even if the completing job is late and the question still answering" do
    setup_game
    assert_predicate @game_question.reload, :answering?

    assert_not_empty answer(right_answer(@game_question), after: 30).errors
  end

  # Wrong, missing, streaks

  test "wrong and missing answers score 0 and reset the streak" do
    setup_game(players: [users(:two), users(:three)])
    missing = player_for(@game, users(:three))
    @player.update!(current_streak: 2)
    missing.update!(current_streak: 5)
    answer(wrong_answer(@game_question), after: 1)

    complete

    assert_equal [0, 0], [@player.reload.points, @player.current_streak]
    assert_equal [0, 0], [missing.reload.points, missing.current_streak]
  end

  test "consecutive correct answers add up without a streak bonus" do
    setup_game
    answer(right_answer(@game_question), after: Rational(1, 10))
    complete

    second = @game.next_question!
    start_answering(second, started_at: START)
    answer(right_answer(second), after: 10, game_question: second)
    complete(second)

    assert_equal 1000 + 750, @player.reload.points
    assert_equal 2, @player.current_streak
  end

  test "a duplicate completion does not score twice" do
    setup_game
    answer(right_answer(@game_question), after: 10)
    complete

    assert_not GameQuestion.find(@game_question.id).advance_phase!(from: :answering)
    assert_equal 750, @player.reload.points
    assert_equal 1, @player.current_streak
  end

  # Rollout

  test "new games use v2; rows written without a version (before the deploy) are legacy" do
    assert_predicate Game.new, :scoring_v2?

    assert_predicate build_game.reload, :scoring_v2?

    # Like rows that existed at migration time, or games inserted by code deployed before v2.
    quiz = build_quiz
    Game.insert_all!([{ quiz_id: quiz.id, host_id: users(:one).id, key: "pre-v2-game" }])
    assert_predicate Game.find_by!(key: "pre-v2-game"), :scoring_legacy?
  end

  test "a legacy game keeps the old formula and accepts answers until the question completes" do
    setup_game(points: 3, scoring_version: :legacy)
    assert_empty answer(right_answer(@game_question), after: 3).errors

    complete

    # 3 question points + 2 speed bonus (2-4 s), no streak bonus on the first answer
    assert_equal 5, @player.reload.points
    assert_equal 1, @player.current_streak
  end

  test "a legacy game accepts an answer after the duration while the question is still answering" do
    setup_game(points: 3, scoring_version: :legacy)
    assert_empty answer(right_answer(@game_question), after: 25).errors

    complete

    assert_equal 3, @player.reload.points
  end

  test "a v2 game in progress keeps v2 for every question" do
    setup_game(points: 1)
    answer(right_answer(@game_question), after: 10)
    complete

    game = Game.find(@game.id)
    assert_predicate game, :scoring_v2?
    second = game.next_question!
    start_answering(second, started_at: START)
    answer(right_answer(second), after: 5, game_question: second)
    complete(second)

    assert_equal 750 + 875, @player.reload.points
  end

end
