module Api
  module V1
    class ProfilesController < ApplicationController
      before_action :authenticate_user!

      def show
        matches = current_user.matches.order(played_at: :desc)

        render json: {
          user: current_user.public_json,
          statistics: {
            games_played: matches.count,
            best_score: matches.maximum(:score) || 0,
            best_mass: matches.maximum(:max_mass) || 0,
            total_kills: matches.sum(:kills)
          },
          recent_matches: matches.limit(10).map(&:summary)
        }
      end
    end
  end
end
