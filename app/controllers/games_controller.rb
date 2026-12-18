# frozen_string_literal: true

class GamesController < ApplicationController

  before_action :set_game
  before_action :require_host, only: [:start, :next_question, :load_scoreboard]

  helper_method :host_user?

  layout "game"

  # GET /games/:id/host (host only)
  # GET /:key
  def show
    unless host_user?
      # Players join through the invite key; the sequential id must not let anyone in.
      return redirect_to(root_path, alert: "Game not found.") if params[:key].blank?

      @game_player = join_game
    end

    render :show
  end

  # DELETE /games/:id/quit
  def quit
    if host_user?
      @game.update(ended_at: Time.current)

      Turbo::StreamsChannel.broadcast_refresh_to @game

      redirect_to host_game_path(@game)
    else
      player = @game.game_players.find_by(user: current_user)
      player&.destroy!

      Turbo::StreamsChannel.broadcast_refresh_to @game

      redirect_to root_path
    end
  end

  # POST /games/:id/start
  def start
    next_question
  end

  # POST /games/:id/next_question
  def next_question
    return head(:unprocessable_entity) unless @game.ready_for_next_question?

    if (game_question = @game.next_question!)
      PlayGameQuestionJob.perform_later game_question
    elsif @game.ended?
      # The last question was played: show everyone the final scoreboard.
      Turbo::StreamsChannel.broadcast_refresh_to @game
    end

    head :no_content
  end

  # GET /games/:id/load_scoreboard
  def load_scoreboard
    Turbo::StreamsChannel.broadcast_remove_to(@game, target: [@game, :answers])

    Turbo::StreamsChannel.broadcast_replace_to(
      @game,
      target: [@game, :questions_header_actions],
      partial: "games/components/questions_header_actions",
      locals: {
        game_question: @game.current_question,
        host_user: host_user?,
        scoreboard: false
      }
    )

    Turbo::StreamsChannel.broadcast_replace_to(
      @game,
      target: [@game, :results],
      partial: "games/components/scoreboard",
      locals: { game: @game }
    )

    head :no_content
  end

  private

  def set_game
    @game = Game.find_by(key: params[:key]) || Game.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    redirect_to root_path
  end

  def host_user?
    @game.host == current_user
  end

  def require_host
    head :forbidden unless host_user?
  end

  # Finds or adds the current user as a player. Late joiners are welcome until the game ends;
  # after that the user only sees the final scoreboard.
  def join_game
    game_player = @game.game_players.find_by(user: current_user)
    return game_player if game_player || @game.ended?

    game_player = @game.game_players.create!(user: current_user)
    Turbo::StreamsChannel.broadcast_replace_to(
      @game,
      target: [@game, :players_status],
      partial: "games/components/players_status",
      locals: { game: @game }
    )
    game_player
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    # Joined concurrently from another tab (unique index on game_id + user_id).
    @game.game_players.find_by!(user: current_user)
  end

end
