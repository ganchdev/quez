# frozen_string_literal: true

require "test_helper"

class GamePlayerAnswersControllerTest < ActionDispatch::IntegrationTest

  setup do
    @user = users(:one)
    @game = games(:one)
    @game_question = game_questions(:two)
    @correct_answer = answers(:two)
    @incorrect_answer = answers(:incorrect)
    @game_player = game_players(:one)

    set_current_user(@user)
  end

  test "should create player answer" do
    @game_question.update(started_at: 10.seconds.ago, current_phase: :answering)
    @game.update!(current_question: @game_question)

    assert_difference("PlayerAnswer.count") do
      post player_answer_game_path(@game), params: {
        game_question_id: @game_question.id,
        selected_answer_id: @correct_answer.id
      }
    end

    assert_response :success
    response_json = JSON.parse(response.body)
    assert_equal "Answer submitted successfully", response_json["message"]
  end

  test "should return json errors when answering a completed question" do
    @game_question.update_columns(current_phase: GameQuestion.current_phases[:completed])

    assert_no_difference("PlayerAnswer.count") do
      post player_answer_game_path(@game), params: {
        game_question_id: @game_question.id,
        selected_answer_id: @correct_answer.id
      }
    end

    assert_response :unprocessable_entity
    assert_equal "application/json", response.media_type
    assert_equal ["cannot set or change answer after question completed"], response.parsed_body["error"]
  end

  class WithFreshGame < ActionDispatch::IntegrationTest

    setup do
      @game = build_game
      @game.next_question!
      @game_question = @game.current_question
      @player = player_for(@game, users(:two))
      set_current_user(users(:two))
    end

    def submit(answer, game_question: @game_question)
      post player_answer_game_path(@game), params: { game_question_id: game_question.id, selected_answer_id: answer.id }
    end

    test "records correctness and the seconds since answering started" do
      start_answering(@game_question, started_at: 3.seconds.ago)

      submit(right_answer(@game_question))

      assert_response :success
      player_answer = @player.find_answer_for(@game_question)
      assert player_answer.correct
      assert_equal 3, player_answer.time_taken
    end

    test "times the answer from the request's arrival, in milliseconds" do
      freeze_time
      start_answering(@game_question, started_at: Time.current - 5.25)

      submit(right_answer(@game_question))

      assert_response :success
      assert_equal 5250, @player.find_answer_for(@game_question).time_taken_ms
    end

    test "rejects an answer that arrives after the question's duration" do
      start_answering(@game_question, started_at: (@game_question.question.duration + 1).seconds.ago)

      submit(right_answer(@game_question))

      assert_response :unprocessable_entity
      assert_equal [GameQuestion::DEADLINE_ERROR], response.parsed_body["error"]
      assert_nil @player.find_answer_for(@game_question)
    end

    test "submitting again changes the existing answer instead of adding one" do
      start_answering(@game_question)
      submit(right_answer(@game_question))

      assert_no_difference("PlayerAnswer.count") do
        submit(wrong_answer(@game_question))
      end

      assert_not @player.find_answer_for(@game_question).correct
    end

    test "rejects an answer once the question completed" do
      start_answering(@game_question)
      @game_question.completed!

      assert_no_difference("PlayerAnswer.where.not(answer_id: PlayerAnswer::NO_ANSWER_ID).count") do
        submit(right_answer(@game_question))
      end

      assert_response :unprocessable_entity
    end

    test "rejects an answer that belongs to another question" do
      start_answering(@game_question)
      other_question = @game.game_questions.where.not(id: @game_question.id).first

      submit(right_answer(other_question))

      assert_response :not_found
    end

    test "rejects users who are not players of the game" do
      start_answering(@game_question)
      set_current_user(users(:one)) # the host

      submit(right_answer(@game_question))

      assert_response :not_found
    end

    # Was B7: answers were accepted while the question was idle or still being read, and for
    # questions that were not current yet.
    test "rejects answers before the answering phase" do
      [:idle, :reading].each do |phase|
        @game_question.update_columns(current_phase: GameQuestion.current_phases[phase])

        submit(right_answer(@game_question))

        assert_response :unprocessable_entity, "accepted an answer during #{phase}"
      end
    end

    test "rejects answers for a question that is not the current one" do
      start_answering(@game_question)
      upcoming = @game.game_questions.where.not(id: @game_question.id).first

      submit(right_answer(upcoming), game_question: upcoming)

      assert_response :unprocessable_entity
    end

    test "rejects answers once the game ended" do
      start_answering(@game_question)
      @game.update!(ended_at: Time.current)

      submit(right_answer(@game_question))

      assert_response :unprocessable_entity
    end

  end

end
