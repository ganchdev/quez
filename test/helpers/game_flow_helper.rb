# frozen_string_literal: true

# Builds a fresh, self-contained game so gameplay tests don't depend on the
# shared game fixtures (which reuse questions across games and quizzes).
module GameFlowHelper

  # Creates a playable quiz owned by +host+ with +questions+ questions, each
  # worth +points+ and having one correct ("Right N") and one wrong ("Wrong N") answer.
  def build_quiz(host: users(:one), questions: 2, points: 3, duration: 20)
    quiz = host.quizzes.create!(title: "Flow quiz")
    questions.times do |i|
      question = quiz.questions.create!(text: "Question #{i + 1}?", points: points, duration: duration)
      question.answers.create!(text: "Right #{i + 1}", correct: true)
      question.answers.create!(text: "Wrong #{i + 1}", correct: false)
    end
    quiz
  end

  # Creates a game for a new quiz and joins +players+ (users) to it. New games score with v2;
  # pass scoring_version: :legacy for a game created before v2 was deployed.
  # Returns the game.
  def build_game(host: users(:one), players: [users(:two), users(:three)], scoring_version: :v2, **quiz_options)
    game = build_quiz(host: host, **quiz_options).games.create!(host: host, scoring_version: scoring_version)
    players.each { |user| game.game_players.create!(user: user) }
    game
  end

  def right_answer(game_question)
    game_question.question.answers.find_by!(correct: true)
  end

  def wrong_answer(game_question)
    game_question.question.answers.find_by!(correct: false)
  end

  def player_for(game, user)
    game.game_players.find_by!(user: user)
  end

  # Moves a game question to the answering phase the way the job does.
  def start_answering(game_question, started_at: Time.current)
    game_question.update!(current_phase: :reading)
    game_question.update!(current_phase: :answering, started_at: started_at)
  end

end
