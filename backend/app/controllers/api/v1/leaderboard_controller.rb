module Api
  module V1
    class LeaderboardController < ApplicationController
      before_action :authenticate_user!

      def index
        render json: { entries: Leaderboard.entries }
      end
    end
  end
end
