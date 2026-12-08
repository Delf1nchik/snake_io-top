module Api
  module V1
    class GameController < ApplicationController
      before_action :authenticate_user!

      def start
        room = Game::RoomRegistry.start_for(current_user)
        render json: { room_id: room.id, state: room.snapshot }, status: :created
      rescue Game::Store::UnavailableError
        render json: { error: "Игровой сервер временно недоступен" }, status: :service_unavailable
      end

      def input
        angle = Float(params[:angle], exception: false)
        unless angle&.finite?
          return render json: { error: "Угол должен быть конечным числом" }, status: :unprocessable_entity
        end

        sequence = Integer(params[:sequence], exception: false) if params.key?(:sequence)
        if params.key?(:sequence) && (!sequence || sequence.negative?)
          return render json: { error: "Порядковый номер ввода должен быть неотрицательным целым числом" }, status: :unprocessable_entity
        end

        room_id = Game::Store.active_room_id(current_user.id)
        return render json: { error: "Сначала начните игру" }, status: :not_found unless room_id

        Game::RoomRegistry.ensure_started(room_id)
        result = Game::Room.apply_input(
          room_id,
          angle: angle,
          boost: ActiveModel::Type::Boolean.new.cast(params[:boost]),
          sequence: sequence
        )

        case result
        when :ok
          head :no_content
        when :stale
          head :no_content
        when :finished
          render json: { error: "Матч уже завершён" }, status: :conflict
        when :busy
          render json: { error: "Игровая комната занята, повторите ввод" }, status: :service_unavailable
        else
          render json: { error: "Игровая комната не найдена" }, status: :not_found
        end
      rescue Game::Store::UnavailableError
        render json: { error: "Игровой сервер временно недоступен" }, status: :service_unavailable
      end

      def state
        snapshot = Game::RoomRegistry.snapshot_for(current_user.id)
        return render json: { error: "Активная игра не найдена" }, status: :not_found unless snapshot

        render json: snapshot
      rescue Game::Store::UnavailableError
        render json: { error: "Игровой сервер временно недоступен" }, status: :service_unavailable
      end
    end
  end
end
