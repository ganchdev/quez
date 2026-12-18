# frozen_string_literal: true

require "test_helper"
require "turbo/broadcastable/test_helper"

class GamesControllerTest < ActionDispatch::IntegrationTest

  include Turbo::Broadcastable::TestHelper

  setup do
    @host = users(:one)
    @game = build_game(host: @host, players: [users(:two), users(:three)], questions: 2)
    set_current_user(@host)
  end

  # Plays every question: users(:two) answers right, users(:three) answers wrong.
  def play_all_questions(game)
    game.game_questions.order(:id).each do |game_question|
      game.update!(current_question: game_question)
      start_answering(game_question, started_at: 1.second.ago)
      answer!(game, users(:two), game_question, right_answer(game_question))
      answer!(game, users(:three), game_question, wrong_answer(game_question))
      game_question.completed!
    end
  end

  def answer!(game, user, game_question, answer)
    player_for(game, user).player_answers.create!(
      game_question: game_question, answer: answer, correct: answer.correct, time_taken: 1
    )
  end

  def new_user(name = "Late Comer")
    User.create!(name: name, first_name: "Late", last_name: "Comer", email: "#{name.parameterize}@email.dev",
                 image: "https://example.com")
  end

  # --- show / join -------------------------------------------------------

  test "host sees the start screen and is not added as a player" do
    assert_no_difference("GamePlayer.count") do
      get host_game_path(@game)
    end

    assert_response :success
    assert_select "a", text: "Start the game"
  end

  test "a user joining by key becomes a player once and the lobby is updated" do
    user = new_user
    set_current_user(user)

    assert_difference("GamePlayer.count", 1) do
      assert_turbo_stream_broadcasts(@game, count: 1) { get join_game_path(@game.key) }
      get join_game_path(@game.key)
    end

    assert_response :success
    assert_includes @game.players.reload, user
  end

  test "an unknown game key redirects home" do
    get join_game_path("does-not-exist")

    assert_redirected_to root_path
  end

  test "renders every question phase for host and player" do
    @game.next_question!
    game_question = @game.current_question

    %w[idle reading answering completed].each do |phase|
      game_question.update_columns(current_phase: GameQuestion.current_phases[phase], started_at: Time.current)

      [@host, users(:two)].each do |user|
        set_current_user(user)
        get join_game_path(@game.key)
        assert_response :success, "#{phase} phase failed to render for #{user.name}"
      end
    end
  end

  test "player sees the answer form while answering and a locked form after answering" do
    @game.next_question!
    game_question = @game.current_question
    start_answering(game_question)
    set_current_user(users(:two))

    get join_game_path(@game.key)
    assert_select "input[type=radio][name=selected_answer_id]:not([disabled])", count: 2

    answer!(@game, users(:two), game_question, right_answer(game_question))
    get join_game_path(@game.key)
    assert_select "input[type=radio][name=selected_answer_id][disabled]", count: 2
  end

  test "end screen shows the final scoreboard" do
    play_all_questions(@game)
    @game.update!(ended_at: Time.current)

    get host_game_path(@game)

    assert_response :success
    assert_select ".scoreboard li", count: 2
  end

  # Regression. Before the fix: GamesController#show added anyone who opened the link as a
  # player, even after the game ended.
  test "joining an ended game does not add a player" do
    play_all_questions(@game)
    @game.update!(ended_at: Time.current)
    set_current_user(new_user)

    assert_no_difference("GamePlayer.count") do
      get join_game_path(@game.key)
    end
  end

  # Regression. Before the fix: _scoreboard.html.erb calls `.time_taken` on the current question's answer of each
  # top-3 player; a player without one (joined after the question completed, or after the
  # game ended) raises NoMethodError and breaks the end screen for everyone.
  test "end screen renders when a top-3 player has no answer for the last question" do
    play_all_questions(@game)
    @game.update!(ended_at: Time.current)
    @game.game_players.create!(user: new_user)

    get host_game_path(@game)

    assert_response :success
    assert_select ".scoreboard li", count: 3
    assert_select ".scoreboard-player-duration", count: 2 # the late joiner has no answer time
  end

  # Regression (authorization). Before the fix: the invite key is the only secret, but /games/:id/host accepts
  # any sequential game id and joins whoever opens it as a player.
  test "a non-host opening the host url by id is not joined to the game" do
    set_current_user(new_user)

    assert_no_difference("GamePlayer.count") do
      get host_game_path(@game)
    end
    assert_redirected_to root_path
  end

  # --- start / next_question --------------------------------------------

  test "host starts the game on the first question and enqueues the question job" do
    first = @game.game_questions.order(:id).first

    assert_enqueued_with(job: PlayGameQuestionJob, args: [first]) do
      post start_game_path(@game)
    end

    assert_response :no_content
    assert_equal first, @game.reload.current_question
  end

  test "a player cannot start the game" do
    set_current_user(users(:two))

    assert_no_enqueued_jobs do
      post start_game_path(@game)
    end

    assert_nil @game.reload.current_question
  end

  test "starting twice while the first question has not begun does not enqueue a second job" do
    post start_game_path(@game)

    assert_no_enqueued_jobs do
      post start_game_path(@game)
    end
  end

  test "host moves to the next question after the current one completed" do
    first, second = @game.game_questions.order(:id).to_a
    @game.update!(current_question: first)
    first.update!(current_phase: :completed)

    assert_enqueued_with(job: PlayGameQuestionJob, args: [second]) do
      post next_question_game_path(@game)
    end

    assert_equal second, @game.reload.current_question
  end

  # Regression. Before the fix: next_question only refuses while the current question is idle. A double click on
  # "Next" (or "Start") once the worker picked up the job skips a question and leaves two
  # jobs running.
  test "next_question does nothing while the current question is still being played" do
    first = @game.game_questions.order(:id).first
    @game.update!(current_question: first)

    [:reading, :answering].each do |phase|
      first.update_columns(current_phase: GameQuestion.current_phases[phase])

      assert_no_enqueued_jobs do
        post next_question_game_path(@game)
      end
      assert_equal first, @game.reload.current_question, "skipped the question during #{phase}"
    end
  end

  # Regression. Before the fix: on the last question "To scoreboard" calls next_question, which ends the game but
  # still enqueues PlayGameQuestionJob for the (completed) last question. The job replays it
  # and awards its points again (see PlayGameQuestionJobTest).
  test "ending the game from the last question does not replay it" do
    play_all_questions(@game)

    assert_no_enqueued_jobs do
      post next_question_game_path(@game)
    end

    assert_not_nil @game.reload.ended_at
  end

  test "ending the game refreshes everyone to the final scoreboard" do
    play_all_questions(@game)

    assert_turbo_stream_broadcasts(@game, count: 1) do
      post next_question_game_path(@game)
    end
  end

  test "next_question is refused once the game ended" do
    play_all_questions(@game)
    @game.update!(ended_at: Time.current)

    assert_no_enqueued_jobs do
      post next_question_game_path(@game)
    end
    assert_response :unprocessable_entity
  end

  test "host-only actions are forbidden for players" do
    set_current_user(users(:two))

    post start_game_path(@game)
    assert_response :forbidden
    post next_question_game_path(@game)
    assert_response :forbidden
    get load_scoreboard_game_path(@game)
    assert_response :forbidden
  end

  # --- load_scoreboard ----------------------------------------------------

  test "host loads the scoreboard for everyone" do
    play_all_questions(@game)

    assert_turbo_stream_broadcasts(@game, count: 3) do
      get load_scoreboard_game_path(@game)
    end
    assert_response :no_content
  end

  # Regression (authorization). Before the fix: load_scoreboard has no host check, so any player can switch
  # everyone's screen to the scoreboard (and hide the answers) mid-question.
  test "a player cannot load the scoreboard" do
    play_all_questions(@game)
    set_current_user(users(:two))

    assert_no_turbo_stream_broadcasts(@game) do
      get load_scoreboard_game_path(@game)
    end
  end

  # --- quit ----------------------------------------------------------------

  test "a player quitting leaves the game" do
    set_current_user(users(:two))

    assert_difference("GamePlayer.count", -1) do
      delete quit_game_path(@game)
    end

    assert_redirected_to root_path
  end

  test "the host quitting ends the game" do
    delete quit_game_path(@game)

    assert_not_nil @game.reload.ended_at
    assert_redirected_to host_game_path(@game)
  end

end
