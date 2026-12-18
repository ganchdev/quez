# frozen_string_literal: true

class PlayGameQuestionJob < ApplicationJob

  queue_as :default

  # Plays one question: reading countdown, answering countdown, then completion (scoring).
  # Every phase change is a compare-and-set (GameQuestion#advance_phase!), so a duplicate or
  # replayed job for a question that already started stops instead of playing it again.
  def perform(game_question)
    return unless game_question.advance_phase!(from: :idle)

    Turbo::StreamsChannel.broadcast_refresh_to game_question.game
    Turbo::StreamsChannel.broadcast_refresh_to game_question
    broadcast_countdown_timer(game_question, 5)

    return unless game_question.advance_phase!(from: :reading)

    Turbo::StreamsChannel.broadcast_refresh_to game_question
    broadcast_countdown_timer(game_question, game_question.question.duration)

    return unless game_question.advance_phase!(from: :answering)

    Turbo::StreamsChannel.broadcast_refresh_to game_question
  end

  private

  def broadcast_countdown_timer(game_question, seconds)
    remaining = seconds

    loop do
      if game_question.answering? && game_question.all_answered? && remaining > 5
        remaining = 5
      end

      Turbo::StreamsChannel.broadcast_update_to(
        game_question,
        target: [game_question, :timer],
        partial: "games/components/timer",
        locals: { game_question: game_question, seconds: remaining }
      )

      sleep 1

      remaining -= 1

      break if remaining.zero?
    end
  end

end
