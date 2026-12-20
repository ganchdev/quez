# frozen_string_literal: true

require "application_system_test_case"

# Drives one complete game through three real browser sessions. After the initial visits,
# every screen change must arrive through Turbo/Action Cable and the real question job.
class MultiplayerGameSmokeTest < ApplicationSystemTestCase

  AVATAR = "data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw=="
  WAIT_SECONDS = 30

  setup do
    @previous_queue_adapter = ActiveJob::Base.queue_adapter
    @previous_omniauth_test_mode = OmniAuth.config.test_mode
    @previous_mock_auth = OmniAuth.config.mock_auth

    # The default test adapter only records jobs: use an in-process worker so the real
    # question job runs alongside the browser sessions. Action Cable's test adapter already
    # extends Async, so broadcasts reach the browsers in the same process.
    @job_adapter = ActiveJob::QueueAdapters::AsyncAdapter.new(min_threads: 1, max_threads: 4)
    ActiveJob::Base.queue_adapter = @job_adapter

    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth = @previous_mock_auth.dup

    @host = create_user("Host")
    @alice = create_user("Alice")
    @bob = create_user("Bob")
    # The minimum duration keeps the timed round predictable; the first round ends once both
    # players answer, while Bob sitting out the second round waits for the full timer.
    @quiz = build_quiz(host: @host, questions: 2, points: 3, duration: 10)
  end

  def before_teardown
    super
  ensure
    quit_browser_sessions
  end

  teardown do
    @job_adapter&.shutdown
  ensure
    ActiveJob::Base.queue_adapter = @previous_queue_adapter
    OmniAuth.config.test_mode = @previous_omniauth_test_mode
    OmniAuth.config.mock_auth = @previous_mock_auth
  end

  test "host and players follow a complete game through live updates" do
    sign_in_all
    host_plays_quiz_and_players_join
    play_first_question
    host_advances_to_second_question
    play_second_question
    host_finishes_game
    assert_final_scoreboard
  end

  private

  # Chrome rejects Capybara's wildcard CDP storage clear during reset!, so close the
  # sessions explicitly after the failure screenshot but before reset_sessions!.
  def quit_browser_sessions
    [:host, :alice, :bob].each do |session_name|
      using_session(session_name) { page.quit }
    end
  end

  def create_user(name)
    User.create!(
      name: name,
      email: "#{name.parameterize}@quez.test",
      first_name: name,
      last_name: "Tester",
      image: AVATAR
    )
  end

  def sign_in_all
    sign_in(:host, @host)
    sign_in(:alice, @alice)
    sign_in(:bob, @bob)
  end

  def sign_in(session_name, user)
    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
      provider: "github",
      uid: user.id.to_s,
      info: {
        email: user.email,
        name: user.name,
        first_name: user.first_name,
        last_name: user.last_name,
        image: user.image
      }
    )

    using_session(session_name) do
      visit "/auth/github/callback"
      assert_text "New quiz"
    end
  end

  def host_plays_quiz_and_players_join
    using_session(:host) do
      visit quiz_path(@quiz)
      click_button "▶ Play"
      assert_text "Start the game"
    end

    @game = @quiz.games.order(:id).last
    @game_questions = @game.game_questions.order(:id).to_a

    using_session(:alice) { visit "/#{@game.key}" }
    using_session(:bob) { visit "/#{@game.key}" }

    using_session(:host) do
      assert_text "Alice", wait: WAIT_SECONDS
      assert_text "Bob", wait: WAIT_SECONDS
      assert_text "Players joined (2)", wait: WAIT_SECONDS
    end
  end

  def play_first_question
    using_session(:host) { click_link "Start the game" }

    wait_for_answer_controls(:alice, 1)
    wait_for_answer_controls(:bob, 1)

    submit_answer(:alice, "Right 1", right_answer(@game_questions.first))
    submit_answer(:bob, "Wrong 1", wrong_answer(@game_questions.first))

    using_session(:host) do
      assert_link "Next →", wait: WAIT_SECONDS
    end

    using_session(:alice) do
      assert_selector ".answer-label.answer-label-correct", text: "Right 1", wait: WAIT_SECONDS
    end
    using_session(:bob) do
      assert_selector ".answer-label.selected", text: "Wrong 1", wait: WAIT_SECONDS
    end
  end

  def wait_for_answer_controls(session_name, number)
    using_session(session_name) do
      assert_selector ".answer-label", text: "Right #{number}", wait: WAIT_SECONDS
      assert_selector ".answer-label", text: "Wrong #{number}", wait: WAIT_SECONDS
      assert_selector "input[type=radio]:not([disabled])", count: 2, visible: :all
    end
  end

  def submit_answer(session_name, label_text, answer)
    using_session(session_name) do
      find(".answer-label", text: label_text).click
      assert_selector "input#answer_#{answer.id}:checked + .answer-label", text: label_text, wait: WAIT_SECONDS
    end
  end

  def host_advances_to_second_question
    using_session(:host) do
      click_link "Next →"
      assert_selector "a[href='#{next_question_game_path(@game)}']", text: "Next →", wait: WAIT_SECONDS
      click_link "Next →"
    end
  end

  def play_second_question
    wait_for_answer_controls(:alice, 2)
    wait_for_answer_controls(:bob, 2)

    submit_answer(:alice, "Right 2", right_answer(@game_questions.second))
    using_session(:bob) do
      assert_no_selector "input[type=radio]:checked", visible: :all
    end

    using_session(:host) do
      assert_link "Next →", wait: WAIT_SECONDS
    end
  end

  def host_finishes_game
    using_session(:host) do
      click_link "Next →"
      assert_link "To scoreboard", wait: WAIT_SECONDS
      click_link "To scoreboard"
    end
  end

  def assert_final_scoreboard
    [:host, :alice, :bob].each do |session_name|
      using_session(session_name) do
        assert_selector ".questions-completed .scoreboard li", count: 2, wait: WAIT_SECONDS
        names = all(".scoreboard-player-name").map(&:text)
        points = all(".scoreboard-player-points").map { |node| node.text.to_i }

        assert_equal %w[Alice Bob], names
        assert_operator points.first, :>, points.last
      end
    end
  end

end
