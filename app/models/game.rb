# frozen_string_literal: true

# == Schema Information
#
# Table name: games
#
#  id                  :integer          not null, primary key
#  ended_at            :datetime
#  key                 :string           not null
#  scoring_version     :integer          default(1), not null
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  current_question_id :integer
#  host_id             :integer          not null
#  quiz_id             :integer          not null
#
# Indexes
#
#  index_games_on_current_question_id  (current_question_id)
#  index_games_on_host_id              (host_id)
#  index_games_on_key                  (key)
#  index_games_on_quiz_id              (quiz_id)
#
class Game < ApplicationRecord

  # How correct answers are scored. Existing rows default to legacy (column default 1); games
  # created from now on use v2. A game keeps its version, so it is scored one way throughout.
  enum :scoring_version, { legacy: 1, v2: 2 }, prefix: :scoring, default: :v2, validate: true

  belongs_to :quiz
  belongs_to :host, class_name: "User"
  belongs_to :current_question, class_name: "GameQuestion", optional: true
  has_many :game_players, dependent: :destroy
  has_many :players, through: :game_players, source: :user
  has_many :game_questions, dependent: :destroy

  scope :in_progress, -> { where(ended_at: nil) }

  before_create :set_game_key
  after_create :create_game_questions

  def current_question_position
    return nil unless current_question

    game_questions.where(id: ..current_question_id).count
  end

  def ended?
    ended_at.present?
  end

  # The host may move on before the first question and after a question completed, never
  # while one is being played and never after the game ended.
  def ready_for_next_question?
    !ended? && (current_question.nil? || current_question.completed?)
  end

  # Moves to the next question, or ends the game after the last one. The update only applies
  # if the game is still on the question this instance saw (compare-and-set), so concurrent
  # requests advance it once.
  #
  # @return [GameQuestion, nil] the new current question; nil if the game ended or another
  #   request advanced it first
  def next_question!
    return if ended?

    upcoming = game_questions.order(:id)
    upcoming = upcoming.where("id > ?", current_question_id) if current_question_id
    next_game_question = upcoming.first
    changes = next_game_question ? { current_question_id: next_game_question.id } : { ended_at: Time.current }

    claimed = Game.where(id: id, current_question_id: current_question_id, ended_at: nil)
                  .update_all(changes.merge(updated_at: Time.current))
    reload
    next_game_question if claimed == 1
  end

  private

  def set_game_key
    self.key = SecureRandom.alphanumeric(12)
  end

  def create_game_questions
    quiz.questions.order(:position).each do |question|
      game_questions.create(question: question)
    end
  end

end
