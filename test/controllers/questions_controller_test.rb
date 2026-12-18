# frozen_string_literal: true

require "test_helper"

class QuestionsControllerTest < ActionDispatch::IntegrationTest

  setup do
    @user = users(:one)
    @quiz = quizzes(:one)
    @question = questions(:three)

    set_current_user(@user)
  end

  test "should get new" do
    get new_quiz_question_path(@quiz)
    assert_response :success
  end

  test "should create question" do
    assert_difference("Question.count") do
      post quiz_questions_url(@quiz), params: { question: { text: @question.text, quiz_id: @question.quiz_id } }
    end

    assert_redirected_to quiz_question_url(@quiz, Question.last)
  end

  test "should show question" do
    get quiz_question_url(@quiz, @question)
    assert_response :success
  end

  test "should get edit" do
    get edit_quiz_question_url(@quiz, @question)
    assert_response :success
  end

  test "should update question" do
    patch quiz_question_url(@quiz, @question),
          params: { question: { text: @question.text, quiz_id: @question.quiz_id } }
    assert_redirected_to quiz_question_url(@quiz, @question)
  end

  test "should destroy question" do
    assert_difference("Question.count", -1) do
      delete quiz_question_url(@quiz, @question)
    end

    assert_redirected_to quiz_path(@quiz)
  end

  test "position redirects back to the referring page" do
    referer = quiz_url(@quiz)

    post position_quiz_question_url(@quiz, @question), params: { direction: "up" },
                                                       headers: { "HTTP_REFERER" => referer }

    assert_redirected_to referer
  end

  test "button_to hidden fields do not set autocomplete" do
    get quiz_question_url(@quiz, @question)

    assert_select "form input[type=hidden][name=_method]" do |inputs|
      inputs.each { |input| assert_nil input["autocomplete"] }
    end
  end

  test "moves a question and goes back to the page it came from" do
    first = @quiz.questions.positioned.first
    second = @quiz.questions.positioned.second

    post position_quiz_question_url(@quiz, second), params: { direction: "up" },
                                                    headers: { "HTTP_REFERER" => quiz_url(@quiz) }

    assert_redirected_to quiz_url(@quiz)
    assert_equal [second, first], @quiz.questions.positioned.first(2)
  end

  test "moving without a referer goes back to the quiz" do
    post position_quiz_question_url(@quiz, @question), params: { direction: "down" }

    assert_redirected_to quiz_path(@quiz)
  end

  test "an unknown move direction is rejected" do
    post position_quiz_question_url(@quiz, @question), params: { direction: "sideways" }

    assert_response :unprocessable_entity
  end

  test "a question used by a game in progress cannot be destroyed" do
    quiz = build_quiz(host: @user)
    question = quiz.questions.first
    game = quiz.games.create!(host: @user)

    assert_no_difference("Question.count") do
      delete quiz_question_url(quiz, question)
    end
    assert_redirected_to quiz_question_path(quiz, question)
    assert_match "game in progress", flash[:alert]

    game.update!(ended_at: Time.current)
    assert_difference("Question.count", -1) do
      delete quiz_question_url(quiz, question)
    end
  end

end
