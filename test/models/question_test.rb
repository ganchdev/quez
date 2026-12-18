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

require "test_helper"

class QuestionTest < ActiveSupport::TestCase

  def setup
    @question = Question.new(text: "What is Ruby?", quiz: quizzes(:one))
  end

  test "should be valid with valid attributes" do
    assert @question.valid?
  end

  test "should belong to a quiz" do
    assert_respond_to @question, :quiz
  end

  test "should have many answers" do
    assert_respond_to @question, :answers
  end

  test "should have a text" do
    @question.text = nil
    assert_not @question.valid?
  end

  test "should allow attaching an image" do
    @question.image.attach(io: File.open("test/fixtures/files/sample_image.png"), filename: "sample_image.png",
                           content_type: "image/png")
    assert @question.image.attached?
  end

  # Exercises the real image backend (libvips via ruby-vips), so a missing backend fails here.
  test "analyzes an attached image and processes the variant the views use" do
    @question.save!
    @question.image.attach(io: file_fixture("sample_image.png").open, filename: "sample_image.png",
                           content_type: "image/png")
    @question.image.analyze

    assert_equal({ width: 800, height: 400 }, @question.image.metadata.symbolize_keys.slice(:width, :height))

    variant_blob = @question.image.representation(resize_to_limit: [500, 500]).processed.image.blob
    variant_blob.analyze

    assert_equal({ width: 500, height: 250 }, variant_blob.metadata.symbolize_keys.slice(:width, :height))
  end

  test "validates points within range" do
    question = Question.new(text: "Sample Question", quiz: quizzes(:one))

    question.points = 0
    assert_not question.valid?
    assert_includes question.errors[:points], "must be greater than 0"

    question.points = 11
    assert_not question.valid?
    assert_includes question.errors[:points], "must be less than or equal to 10"

    question.points = 5
    assert question.valid?
  end

  test "validates duration within range" do
    question = Question.new(text: "Sample Question", quiz: quizzes(:one), points: 10)

    question.duration = 9
    assert_not question.valid?
    assert_includes question.errors[:duration], "must be greater than or equal to 10"

    question.duration = 101
    assert_not question.valid?
    assert_includes question.errors[:duration], "must be less than or equal to 100"

    question.duration = 90
    assert question.valid?
  end

  # test "should have more than 2 answers" do
  #   @question.save
  #   @question.answers.build(text: "A programming language", correct: true)

  #   assert_not @question.valid?
  # end

  # test "should have less than 6 answers" do
  #   @question.save
  #   @question.answers.build(text: "A programming language", correct: true)
  #   @question.answers.build(text: "A programming language", correct: true)
  #   @question.answers.build(text: "A programming language", correct: true)
  #   @question.answers.build(text: "A programming language", correct: true)
  #   @question.answers.build(text: "A programming language", correct: true)
  #   @question.answers.build(text: "A programming language", correct: true)
  #   @question.answers.build(text: "A programming language", correct: true)

  #   assert_not @question.valid?
  # end

end
