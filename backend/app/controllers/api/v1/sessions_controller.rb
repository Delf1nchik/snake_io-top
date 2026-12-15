module Api
  module V1
    class SessionsController < ApplicationController
      before_action :authenticate_user!, only: :destroy

      def create
        user = User.find_by(email: params[:email].to_s.strip.downcase)
        if user&.authenticate(params[:password])
          render json: session_payload(user)
        else
          render json: { error: "Неверный email или пароль" }, status: :unauthorized
        end
      end

      def destroy
        current_user.end_session!
        disconnect_live_sessions
        head :no_content
      end

      private

      def disconnect_live_sessions
        ActionCable.server.remote_connections.where(current_user: current_user).disconnect(reconnect: false)
      rescue Redis::BaseError => error
        Rails.logger.warn("Action Cable: не удалось закрыть подключения (#{error.class})")
      end
    end
  end
end
