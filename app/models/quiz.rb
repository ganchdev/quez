# frozen_string_literal: true

# == Schema Information
#
# Table name: quizzes
#
#  id         :integer          not null, primary key
#  title      :string
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  user_id    :integer          not null
#
# Indexes
#
#  index_quizzes_on_user_id  (user_id)
#

class Quiz < ApplicationRecord

  belongs_to :user
  # Checked before the questions are destroyed: a live game would lose its questions.
  before_destroy :ensure_no_game_in_progress, prepend: true

  has_many :questions, dependent: :destroy
  has_many :games

  validates :title, presence: true

  attr_accessor :playable_error

  def playable?
    if questions.empty?
      self.playable_error = "Quiz is not playable because there are no questions in this quiz"
      false
    elsif questions.any? { |q| q.answers.count < 2 }
      self.playable_error = "Quiz is not playable because some questions have fewer than 2 answers."
      false
    elsif !questions.all? { |q| q.answers.exists?(correct: true) }
      self.playable_error = "Quiz is not playable because some questions don't have correct answers"
      false
    else
      true
    end
  end

  private

  def ensure_no_game_in_progress
    return unless games.in_progress.exists?

    errors.add(:base, "Quiz has a game in progress. Quit the game before deleting the quiz.")
    throw :abort
  end

end
