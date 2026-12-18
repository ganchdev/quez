# frozen_string_literal: true

# == Schema Information
#
# Table name: game_questions
#
#  id            :integer          not null, primary key
#  current_phase :integer          default("idle"), not null
#  started_at    :datetime
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  game_id       :integer          not null
#  question_id   :integer          not null
#
# Indexes
#
#  index_game_questions_on_game_id      (game_id)
#  index_game_questions_on_question_id  (question_id)
#
class GameQuestion < ApplicationRecord

  enum :current_phase, { idle: 0, reading: 1, answering: 2, completed: 3 }

  belongs_to :game
  belongs_to :question
  has_many :player_answers, dependent: :destroy

  # Phase order a question is played in; each step is taken once, by PlayGameQuestionJob.
  PHASE_TRANSITIONS = { idle: :reading, reading: :answering, answering: :completed }.freeze

  def all_answered?
    player_answers.count == game.game_players.count
  end

  def answers_count
    player_answers.group(:answer_id).count
  end

  # Moves the question from +from+ to the next phase with a compare-and-set update, so a
  # phase is entered (and the question scored) only once even if two jobs or requests race.
  # Entering answering sets started_at; entering completed scores the players.
  #
  # @param [Symbol, String] from the phase the question is expected to be in
  # @return [Boolean] false if the question was not in +from+ (someone else moved it)
  def advance_phase!(from:)
    to = PHASE_TRANSITIONS.fetch(from.to_sym)
    now = Time.current
    attributes = { current_phase: self.class.current_phases.fetch(to.to_s), updated_at: now }
    attributes[:started_at] = now if to == :answering

    transaction do
      claimed = self.class.where(id: id, current_phase: self.class.current_phases.fetch(from.to_s))
                    .update_all(attributes)
      next false unless claimed == 1

      reload
      reward_players if completed?
      true
    end
  end

  # Records or changes +game_player+'s answer. Accepted only while this is the game's current
  # question, it is being answered and the game has not ended. The checks run on fresh data
  # inside a transaction that locks this row (FOR UPDATE on Postgres; SQLite serializes write
  # transactions), so an answer cannot slip in after advance_phase! completed and scored it.
  #
  # @return [PlayerAnswer] with errors if the answer was rejected
  def record_answer(game_player, answer, at: Time.current)
    attempts = 0
    begin
      attempts += 1
      transaction(requires_new: true) do
        lock!
        player_answer = player_answers.find_or_initialize_by(game_player: game_player)
        if open_for_answers?
          player_answer.update(answer: answer, correct: answer.correct,
                               time_taken: started_at && (at - started_at).round)
        else
          message = completed? ? PlayerAnswer::COMPLETED_ERROR : "This question is not open for answers"
          player_answer.errors.add(:base, message)
        end
        player_answer
      end
    rescue ActiveRecord::RecordNotUnique
      # A concurrent first answer from the same player won the insert: update that one instead.
      retry if attempts < 2
      raise
    end
  end

  private

  def open_for_answers?
    answering? && game.current_question_id == id && !game.ended?
  end

  def reward_players
    game.game_players.find_each do |player|
      current_question_answer = player.player_answers.find_by(game_question_id: id)
      unless current_question_answer
        # player did not answer
        player.player_answers.create!(game_question: self, answer_id: PlayerAnswer::NO_ANSWER_ID, correct: false)
      end

      if current_question_answer&.correct
        player.award_points!(question.points, current_question_answer.time_taken)
      else
        player.update!(current_streak: 0)
      end
    end
  end

end
