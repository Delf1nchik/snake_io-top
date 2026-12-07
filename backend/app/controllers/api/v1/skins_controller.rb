module Api
  module V1
    class SkinsController < ApplicationController
      before_action :authenticate_user!

      def index
        render json: {
          skins: Skin.order(:price, :name).map do |skin|
            { id: skin.id, name: skin.name, price: skin.price, color: skin.color }
          end
        }
      end
    end
  end
end
