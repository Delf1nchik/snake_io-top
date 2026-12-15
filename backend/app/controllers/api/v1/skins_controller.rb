module Api
  module V1
    class SkinsController < ApplicationController
      before_action :authenticate_user!
      before_action :load_skin, except: :index

      def index
        owned = current_user.skin_ids
        active = current_user.equipped_skin
        render json: {
          coins: current_user.coins,
          skins: Skin.order(:price, :name).map do |skin|
            { id: skin.id, name: skin.name, price: skin.price, color: skin.color,
              owned: skin.price.zero? || owned.include?(skin.id), active: skin == active }
          end
        }
      end

      def purchase
        return index if current_user.purchase(@skin)

        render json: { error: "Недостаточно монет" }, status: :unprocessable_entity
      end

      def equip
        return render json: { error: "Скин не приобретён" }, status: :forbidden unless current_user.owns_skin?(@skin)

        current_user.update!(active_skin: @skin)
        index
      end

      private

      def load_skin
        @skin = Skin.find_by(id: params[:id])
        render json: { error: "Скин не найден" }, status: :not_found unless @skin
      end
    end
  end
end
