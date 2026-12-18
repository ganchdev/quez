# frozen_string_literal: true

require "test_helper"

# Races on real, separate SQLite connections. The other gameplay tests simulate races with stale
# copies inside one transaction; these check that SQLite's serialized IMMEDIATE write
# transactions, busy_timeout, the unique indexes and the compare-and-set phase changes hold up
# when requests and jobs really run at the same time.
#
# Assertions are about outcomes only, never timing, so the tests stay deterministic.
class GameQuestionConcurrencyTest < ActiveSupport::TestCase

  # Threads need their own connections and must see each other's commits. Rails reloads the
  # fixtures (and so wipes the rows created here) before the next transactional test.
  self.use_transactional_tests = false

  PLAYERS = 12

  setup do
    users = Array.new(PLAYERS) do |i|
      User.create!(name: "Racer #{i}", first_name: "Racer", last_name: i.to_s, email: "racer#{i}@example.com")
    end
    @game = build_game(players: users, points: 3)
    @game.next_question!
    @game_question = @game.current_question
    @game_question.advance_phase!(from: :idle)
    @game_question.advance_phase!(from: :reading)
    @players = @game.game_players.order(:id).to_a
  end

  test "players answering at the same moment are all recorded" do
    results = race(@players.each_with_index.to_a) do |player, i|
      answer = i.even? ? right_answer(@game_question) : wrong_answer(@game_question)
      GameQuestion.find(@game_question.id).record_answer(GamePlayer.find(player.id), answer)
    end

    assert_empty(results.flat_map { |answer| answer.errors.full_messages })
    assert_equal PLAYERS, @game_question.player_answers.count
  end

  test "a double submit from one player keeps a single answer" do
    player = @players.first
    answers = [right_answer(@game_question), wrong_answer(@game_question)] * 2
    results = race(answers) do |answer|
      GameQuestion.find(@game_question.id).record_answer(GamePlayer.find(player.id), answer)
    end

    assert_empty(results.flat_map { |answer| answer.errors.full_messages })
    assert_equal 1, @game_question.player_answers.where(game_player: player).count
  end

  test "two jobs completing the question at the same moment score it once" do
    @game_question.record_answer(@players.first, right_answer(@game_question))

    results = race([1, 2]) { GameQuestion.find(@game_question.id).advance_phase!(from: :answering) }

    assert_equal 1, results.count(true), "exactly one job claims the completion"
    assert_equal PLAYERS, @game_question.player_answers.count, "one answer or no-answer row per player"
    assert_equal 1, @game.game_players.where("points > 0").count
  end

  test "answers racing the completion are either scored or rejected, never lost" do
    completer = -> { GameQuestion.find(@game_question.id).advance_phase!(from: :answering) }
    answerers = @players.map do |player|
      lambda do
        GameQuestion.find(@game_question.id).record_answer(GamePlayer.find(player.id), right_answer(@game_question))
      end
    end

    results = race([completer, *answerers], &:call)
    answers = results.drop(1)
    accepted = answers.count { |answer| answer.errors.empty? }

    assert results.first, "the completion should have claimed the phase change"
    assert(answers.all? { |answer| answer.errors.empty? || answer.errors[:base] == [PlayerAnswer::COMPLETED_ERROR] })
    assert_equal PLAYERS, @game_question.player_answers.count, "one answer or no-answer row per player"
    assert_equal accepted, @game.game_players.where("points > 0").count, "every accepted answer is scored"
  end

  private

  # Runs the block for every item in its own thread with its own connection, all released at
  # once. Returns the block results in item order; re-raises the first exception.
  def race(items)
    gate = Queue.new
    threads = items.map do |item|
      Thread.new do
        gate.pop
        ActiveRecord::Base.connection_pool.with_connection { yield item }
      end
    end
    items.size.times { gate << true }
    threads.map(&:value)
  end

end
