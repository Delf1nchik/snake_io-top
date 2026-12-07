module Api
  module V1
    class RegistrationsController < ApplicationController
      def create
        user = User.new(registration_params)
        user.save!
        render json: session_payload(user), status: :created
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.to_hash }, status: :unprocessable_entity
      rescue ActiveRecord::RecordNotUnique
        render json: { errors: { base: ["Такой email или ник уже занят"] } }, status: :unprocessable_entity
      end

      private

      def registration_params
        params.permit(:email, :nickname, :password, :password_confirmation)
      end
    end
  end
end
