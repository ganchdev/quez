# frozen_string_literal: true

require "test_helper"

class QuizzesControllerTest < ActionDispatch::IntegrationTest

  setup do
    @user = users(:one)
    @quiz = quizzes(:one)

    set_current_user(@user)
  end

  test "should get index" do
    get quizzes_url
    assert_response :success
  end

  test "should get new" do
    get new_quiz_url
    assert_response :success
  end

  test "should create quiz" do
    assert_difference("Quiz.count") do
      post quizzes_url, params: { quiz: { title: @quiz.title, user_id: @quiz.user_id } }
    end

    assert_redirected_to quiz_url(Quiz.last)
  end

  test "should show quiz" do
    get quiz_url(@quiz)
    assert_response :success
  end

  test "should get edit" do
    get edit_quiz_url(@quiz)
    assert_response :success
  end

  test "should update quiz" do
    patch quiz_url(@quiz), params: { quiz: { title: @quiz.title, user_id: @quiz.user_id } }
    assert_redirected_to quiz_url(@quiz)
  end

  test "should destroy quiz" do
    @quiz.games.in_progress.update_all(ended_at: Time.current)

    assert_difference("Quiz.count", -1) do
      delete quiz_url(@quiz)
    end

    assert_redirected_to quizzes_url
  end

  test "play starts a game for a playable quiz" do
    quiz = build_quiz(host: @user)

    assert_difference("Game.count", 1) do
      post play_quiz_url(quiz)
    end

    game = Game.last
    assert_redirected_to host_game_path(game)
    assert_equal @user, game.host
    assert_equal quiz.questions.count, game.game_questions.count
  end

  test "play refuses a quiz that is not playable" do
    quiz = @user.quizzes.create!(title: "Empty")

    assert_no_difference("Game.count") do
      post play_quiz_url(quiz)
    end

    assert_redirected_to quiz_url(quiz)
    assert_equal "Quiz is not playable because there are no questions in this quiz", flash[:alert]
  end

  # Authorization: a quiz is only visible to and editable by its owner.
  test "another user's quiz cannot be shown, edited, updated, played or destroyed" do
    other_quiz = quizzes(:two)
    assert_not_equal @user, other_quiz.user

    get quiz_url(other_quiz)
    assert_response :not_found

    get edit_quiz_url(other_quiz)
    assert_response :not_found

    patch quiz_url(other_quiz), params: { quiz: { title: "Hijacked" } }
    assert_response :not_found
    assert_equal "Quiz Two", other_quiz.reload.title

    assert_no_difference("Game.count") do
      post play_quiz_url(other_quiz)
    end
    assert_response :not_found

    assert_no_difference("Quiz.count") do
      delete quiz_url(other_quiz)
    end
    assert_response :not_found
  end

  test "a quiz with a game in progress cannot be destroyed" do
    quiz = build_quiz(host: @user)
    game = quiz.games.create!(host: @user)

    assert_no_difference(["Quiz.count", "Question.count"]) do
      delete quiz_url(quiz)
    end
    assert_redirected_to quiz_url(quiz)
    assert_match "game in progress", flash[:alert]

    game.update!(ended_at: Time.current)
    assert_difference("Quiz.count", -1) do
      delete quiz_url(quiz)
    end
  end

end
