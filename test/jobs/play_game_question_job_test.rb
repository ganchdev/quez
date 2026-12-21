# frozen_string_literal: true

require "test_helper"
require "turbo/broadcastable/test_helper"

class PlayGameQuestionJobTest < ActiveJob::TestCase

  include Turbo::Broadcastable::TestHelper

  setup do
    @game = build_game(points: 3, duration: 20)
    @game.next_question!
    @game_question = @game.current_question
    @player_two = player_for(@game, users(:two))
    @player_three = player_for(@game, users(:three))

    # The job sleeps one second per countdown tick; never really sleep in tests.
    PlayGameQuestionJob.any_instance.stubs(:sleep)
  end

  test "runs the question through reading, answering and completed" do
    PlayGameQuestionJob.perform_now(@game_question)

    @game_question.reload
    assert_predicate @game_question, :completed?
    assert_not_nil @game_question.started_at
  end

  test "scores answers given before the question completes and records a no-answer for the rest" do
    @player_two.player_answers.create!(
      game_question: @game_question, answer: right_answer(@game_question), correct: true,
      time_taken: 1, time_taken_ms: 1000
    )

    PlayGameQuestionJob.perform_now(@game_question)

    # v2: weight 3 => up to 3000; 1 s of 20 s => 3000 * (1 - 0.5 * 1 / 20) = 2925
    assert_equal 2925, @player_two.reload.points
    assert_equal 1, @player_two.current_streak
    assert_equal 0, @player_three.reload.points
    assert_equal 0, @player_three.current_streak

    no_answer = @player_three.find_answer_for(@game_question)
    assert_not_nil no_answer, "a player who did not answer should get a no-answer record"
    assert_equal PlayerAnswer::NO_ANSWER_ID, no_answer.answer_id
    assert_not no_answer.correct
  end

  test "counts down the full reading and answering time when not everyone answered" do
    # 5 reading ticks + 20 answering ticks (question duration)
    PlayGameQuestionJob.any_instance.expects(:sleep).with(1).times(25)

    PlayGameQuestionJob.perform_now(@game_question)
  end

  test "cuts the answering countdown to 5 seconds once every player answered" do
    [@player_two, @player_three].each do |player|
      player.player_answers.create!(game_question: @game_question, answer: wrong_answer(@game_question), correct: false)
    end

    # 5 reading ticks + 5 answering ticks
    PlayGameQuestionJob.any_instance.expects(:sleep).with(1).times(10)

    PlayGameQuestionJob.perform_now(@game_question)
  end

  test "broadcasts phase refreshes and timer ticks to the question stream" do
    [@player_two, @player_three].each do |player|
      player.player_answers.create!(game_question: @game_question, answer: wrong_answer(@game_question), correct: false)
    end

    game_streams = capture_turbo_stream_broadcasts(@game) do
      question_streams = capture_turbo_stream_broadcasts(@game_question) do
        PlayGameQuestionJob.perform_now(@game_question)
      end

      refreshes = question_streams.count { |s| s["action"] == "refresh" }
      timer_updates = question_streams.count do |s|
        s["action"] == "update" && s["target"] == "timer_game_question_#{@game_question.id}"
      end

      assert_equal 3, refreshes, "one refresh per phase change (reading, answering, completed)"
      assert_equal 10, timer_updates, "5 reading ticks + 5 answering ticks (everyone answered)"
    end

    assert_equal(1, game_streams.count { |s| s["action"] == "refresh" })
  end

  # Regression. Before the fix: the job has no state guard. GamesController#next_question re-enqueues it for the
  # last question when the host clicks "To scoreboard", which replays a completed
  # question and awards its points a second time.
  test "does not replay or re-score a question that already completed" do
    @player_two.player_answers.create!(
      game_question: @game_question, answer: right_answer(@game_question), correct: true, time_taken: 1
    )
    PlayGameQuestionJob.perform_now(@game_question)
    points_after_first_run = @player_two.reload.points

    PlayGameQuestionJob.perform_now(@game_question.reload)

    assert_equal points_after_first_run, @player_two.reload.points, "points were awarded twice for the same question"
    assert_predicate @game_question.reload, :completed?
  end

  # Regression. Before the fix: two jobs for the same question (double "Start"/"Next" click, retry after a crash)
  # each walk the phases on their own in-memory copy and each run the scoring callback.
  test "a duplicate job holding a stale copy of the question does not score it again" do
    stale_copy = GameQuestion.find(@game_question.id)
    @player_two.player_answers.create!(
      game_question: @game_question, answer: right_answer(@game_question), correct: true, time_taken: 1
    )

    PlayGameQuestionJob.perform_now(@game_question)
    points_after_first_run = @player_two.reload.points

    PlayGameQuestionJob.perform_now(stale_copy)

    assert_equal points_after_first_run, @player_two.reload.points, "points were awarded twice for the same question"
  end

end
