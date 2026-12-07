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
        head :no_content
      end
    end
  end
end
