module Api
  module V1
    class ProfilesController < ApplicationController
      before_action :authenticate_user!

      def show
        render json: { user: current_user.public_json }
      end
    end
  end
end