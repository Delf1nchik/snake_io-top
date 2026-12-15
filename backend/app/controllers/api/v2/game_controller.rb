module Api
  module V2
    class GameController < ApplicationController
      before_action :authenticate_user!
      before_action :validate_room_id, except: :start
      rescue_from Redis::BaseError, with: :unavailable

      ROOM_ID = /\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/

      def start
        result, id = store.start(current_user.id)
        return unavailable if result == "unavailable"

        skin = current_user.equipped_skin
        render json: { room_id: id, skin_color: skin&.color, skin_name: skin&.name }, status: result == "created" ? :created : :ok
      end

      def input
        angle = Float(params[:angle], exception: false)
        sequence = counter(params[:sequence])
        return invalid("Требуются конечный угол и целое неотрицательное sequence") unless angle&.finite? && sequence

        boost = params.fetch(:boost, false)
        return invalid("boost должен быть true или false") unless boost == true || boost == false

        result = store.input(current_user.id, params[:room_id], angle, sequence, boost: boost)
        respond_to_result(result)
      end

      def state
        after_tick = params.key?(:after_tick) ? counter(params[:after_tick]) : -1
        return invalid("after_tick должен быть целым неотрицательным числом") unless after_tick

        result, snapshot = store.state(current_user.id, params[:room_id], after_tick)
        return respond_to_result(result) unless snapshot

        render body: snapshot, content_type: "application/json"
      end

      def leave
        respond_to_result(store.leave(current_user.id, params[:room_id]))
      end

      def result
        matches = current_user.matches
        game_uid = params[:room_id]
        match = matches.find_by(game_uid: game_uid)
        return render json: match.summary if match
        return render json: { pending: true }, status: :accepted if store.pending_result?(current_user.id, game_uid)

        # Обработчик мог сохранить матч между чтениями и уже удалить его из Redis.
        match = matches.find_by(game_uid: game_uid)
        return render json: match.summary if match

        head :not_found
      end

      private

      def store
        GameV2::RedisStore.shared
      end

      def validate_room_id
        head :not_found unless ROOM_ID.match?(params[:room_id])
      end

      def counter(value)
        text = value.to_s
        return unless /\A[0-9]{1,16}\z/.match?(text)

        number = text.to_i
        number if number <= GameV2::RedisStore::MAX_SEQUENCE
      end

      def respond_to_result(result)
        case result
        when "ok", "empty"
          head :no_content
        when "missing"
          head :not_found
        when "ended"
          head :gone
        when "stale"
          render json: { error: "Команда устарела" }, status: :conflict
        end
      end

      def invalid(message)
        render json: { error: message }, status: :unprocessable_entity
      end

      def unavailable
        render json: { error: "GameV2 временно недоступен" }, status: :service_unavailable
      end
    end
  end
end
