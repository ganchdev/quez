# frozen_string_literal: true

# == Schema Information
#
# Table name: player_answers
#
#  id               :integer          not null, primary key
#  correct          :boolean          not null
#  time_taken       :integer
#  time_taken_ms    :integer
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  answer_id        :integer          not null
#  game_player_id   :integer          not null
#  game_question_id :integer          not null
#
# Indexes
#
#  index_player_answers_on_answer_id                            (answer_id)
#  index_player_answers_on_game_player_id                       (game_player_id)
#  index_player_answers_on_game_player_id_and_game_question_id  (game_player_id,game_question_id) UNIQUE
#  index_player_answers_on_game_question_id                     (game_question_id)
#
class PlayerAnswer < ApplicationRecord

  NO_ANSWER_ID = -1
  COMPLETED_ERROR = "cannot set or change answer after question completed"

  belongs_to :answer, optional: true
  belongs_to :game_player
  belongs_to :game_question

  validates :game_question_id, uniqueness: { scope: :game_player_id, message: "has already been answered" }
  validate :not_created_or_updated_after_game_question_completed, on: [:create, :update]

  private

  def not_created_or_updated_after_game_question_completed
    return if answer_id == NO_ANSWER_ID
    # Ask the database: the loaded game question may be stale if the job completed it meanwhile.
    return unless GameQuestion.completed.exists?(id: game_question_id)

    errors.add(:base, COMPLETED_ERROR)
  end

end
