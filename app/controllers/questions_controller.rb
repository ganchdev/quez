# frozen_string_literal: true

class QuestionsController < ApplicationController

  before_action :set_quiz
  before_action :set_question, only: [:show, :edit, :update, :destroy, :position]

  # GET /quizzes/1/questions/1
  def show
    @answers = @question.answers
  end

  # GET /quizzes/1/questions/new
  def new
    @question = Question.new
  end

  # GET /quizzes/1/questions/1/edit
  def edit
  end

  # POST /quizzes/1/questions
  def create
    @question = @quiz.questions.build(question_params)

    if @question.save
      redirect_to quiz_question_path(@quiz, @question), notice: "Question was successfully created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  # PATCH/PUT /quizzes/1/questions/1
  def update
    if @question.update(question_params)
      redirect_to quiz_question_path(@quiz, @question), notice: "Question was successfully updated.", status: :see_other
    else
      render :edit, status: :unprocessable_entity
    end
  end

  # DELETE /quizzes/1/questions/1
  def destroy
    if @question.destroy
      redirect_to quiz_path(@quiz), notice: "Question was successfully destroyed.", status: :see_other
    else
      redirect_to quiz_question_path(@quiz, @question), alert: @question.errors.full_messages.to_sentence,
                                                        status: :see_other
    end
  end

  # POST /quizzes/1/questions/1/position
  def position
    direction = params.expect(:direction)
    return head(:unprocessable_entity) unless HasPosition::DIRECTIONS.include?(direction)

    @question.move_record!(@quiz, direction)
    redirect_back_or_to quiz_path(@quiz)
  end

  private

  def set_quiz
    @quiz = current_user.quizzes.find(params.expect(:quiz_id))
  end

  def set_question
    @question = @quiz.questions.find(params.expect(:id))
  end

  def question_params
    params.expect(question: [:text, :image, :points, :duration])
  end

end
