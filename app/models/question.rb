# frozen_string_literal: true

# == Schema Information
#
# Table name: questions
#
#  id         :integer          not null, primary key
#  duration   :integer          default(20), not null
#  points     :integer          default(1)
#  position   :integer
#  text       :text
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  quiz_id    :integer          not null
#
# Indexes
#
#  index_questions_on_quiz_id  (quiz_id)
#

class Question < ApplicationRecord

  include HasPosition

  position_scope :quiz

  # Checked before the answers are destroyed: a live game would lose this question.
  before_destroy :ensure_no_game_in_progress, prepend: true

  belongs_to :quiz
  has_many :answers, dependent: :destroy
  has_many :game_questions

  has_one_attached :image

  scope :positioned, -> { order(:position) }

  validates :text, presence: true
  validates :points,
            numericality: {
              only_integer: true,
              greater_than: 0,
              less_than_or_equal_to: 10
            }
  validates :duration,
            numericality: {
              only_integer: true,
              greater_than_or_equal_to: 10,
              less_than_or_equal_to: 100
            }

  validate :image_size

  # Scoring v2: a correct answer is worth up to 1000 points per unit of weight (+points+).
  MAX_POINTS_PER_WEIGHT = 1000

  # @return [Integer] the most a correct answer can score in a v2 game
  def max_points
    MAX_POINTS_PER_WEIGHT * points.to_i
  end

  private

  def ensure_no_game_in_progress
    return unless game_questions.joins(:game).merge(Game.in_progress).exists?

    errors.add(:base, "Question is used in a game in progress. Quit the game before deleting the question.")
    throw :abort
  end

  def image_size
    return unless image.attached? && image.blob.byte_size > 2.megabytes

    errors.add(:image, "is too large. Maximum size is 2 MB.")
  end

end
