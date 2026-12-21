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

  # Scoring v2 (see #time_weighted_points).
  FULL_POINTS_WITHIN_MS = 500
  DEADLINE_ERROR = "The time to answer this question is up"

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
  # question, it is being answered and the game has not ended; in a v2 game also only if it was
  # received within the answering window (see #answer_deadline_error). The checks run on fresh
  # data inside a transaction that locks this row (FOR UPDATE on Postgres; SQLite serializes
  # write transactions), so an answer cannot slip in after advance_phase! completed and scored
  # it. A rejected change leaves the previously accepted answer as it was.
  #
  # @param [Time] at when the answer was received (the request's entry time)
  # @return [PlayerAnswer] with errors if the answer was rejected
  def record_answer(game_player, answer, at: Time.current)
    attempts = 0
    begin
      attempts += 1
      transaction(requires_new: true) do
        lock!
        player_answer = player_answers.find_or_initialize_by(game_player: game_player)
        error = answer_rejection_error(at)
        if error
          player_answer.errors.add(:base, error)
        else
          elapsed = elapsed_since_start(at)
          player_answer.update(answer: answer, correct: answer.correct,
                               time_taken: elapsed&.round, time_taken_ms: elapsed && (elapsed * 1000).floor)
        end
        player_answer
      end
    rescue ActiveRecord::RecordNotUnique
      # A concurrent first answer from the same player won the insert: update that one instead.
      retry if attempts < 2
      raise
    end
  end

  # Scoring v2 for a correct answer: the question's weight (points, 1-10) x 1000 if answered
  # within half a second, otherwise falling linearly to half of that at the deadline.
  #
  # @param [Integer] elapsed_ms milliseconds since the answering phase started
  # @return [Integer]
  def time_weighted_points(elapsed_ms)
    max = question.max_points
    return max if elapsed_ms < FULL_POINTS_WITHIN_MS

    (max * (1 - (Rational(elapsed_ms, 1000) / (2 * question.duration)))).round
  end

  private

  def open_for_answers?
    answering? && game.current_question_id == id && !game.ended?
  end

  # @return [String, nil] why an answer received +at+ is rejected, nil if it is accepted
  def answer_rejection_error(at)
    return PlayerAnswer::COMPLETED_ERROR if completed?
    return "This question is not open for answers" unless open_for_answers?
    return unless game.scoring_v2?

    answer_deadline_error(at)
  end

  # v2 games accept an answer only if it was received inside [started_at, started_at + duration],
  # even if the completing job runs late and the question is still answering.
  def answer_deadline_error(at)
    elapsed = elapsed_since_start(at)
    return "This question is not open for answers" if elapsed.nil? || elapsed.negative?

    DEADLINE_ERROR if elapsed > question.duration
  end

  # Exact (Rational) seconds from the start of the answering phase to +at+; nil before it started.
  def elapsed_since_start(at)
    started_at && (at.to_r - started_at.to_r)
  end

  def reward_players
    game.game_players.find_each do |player|
      current_question_answer = player.player_answers.find_by(game_question_id: id)
      unless current_question_answer
        # player did not answer
        player.player_answers.create!(game_question: self, answer_id: PlayerAnswer::NO_ANSWER_ID, correct: false)
      end

      if !current_question_answer&.correct
        player.update!(current_streak: 0)
      elsif game.scoring_v2?
        player.add_points!(time_weighted_points(elapsed_ms(current_question_answer)))
      else
        player.award_points!(question.points, current_question_answer.time_taken)
      end
    end
  end

  # Answers recorded before time_taken_ms existed only have whole seconds.
  def elapsed_ms(player_answer)
    player_answer.time_taken_ms || (player_answer.time_taken.to_i * 1000)
  end

end
