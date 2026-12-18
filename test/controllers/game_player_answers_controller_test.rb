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
    @game_question.update(started_at: 10.seconds.ago)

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

end
