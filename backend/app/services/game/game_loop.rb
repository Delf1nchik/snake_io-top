module Game
  class GameLoop
    TICK_SECONDS = 0.05
    MAP = { "width" => 3_200, "height" => 2_400 }.freeze
    BOT_COUNT = 12
    FOOD_COUNT = 140
    MAX_FOOD_COUNT = FOOD_COUNT + (BOT_COUNT * 20)
    DEATH_DROP_STRIDE = 2
    BOT_RESPAWN_TICKS = 60
    BOT_NAMES = %w[Лис Рыжик Пиксель Шустрик Клевер Искра Нори Бублик Комета Пончик Мята Финик].freeze
    BOT_COLORS = %w[#38bdf8 #c084fc #fb7185 #fbbf24 #34d399 #60a5fa].freeze

    def self.initial_state(room_id:, user_id:, nickname:)
      center_x = MAP.fetch("width") / 2.0
      center_y = MAP.fetch("height") / 2.0
      player = Snake.spawn(
        id: "player-#{user_id}", nickname: nickname, type: "player", color: "#a3e635",
        x: center_x, y: center_y, angle: 0, mass: 30
      )

      bots = BOT_COUNT.times.map do |index|
        # Расставляем ботов по внешнему кольцу, чтобы в первые секунды они не
        # врезались в игрока, который появляется в центре карты.
        orbit_angle = (2 * Math::PI * index) / BOT_COUNT
        x = center_x + (Math.cos(orbit_angle) * 1_100)
        y = center_y + (Math.sin(orbit_angle) * 850)
        angle = Math.atan2(center_y - y, center_x - x)
        Bot.spawn(
          id: "bot-#{index + 1}", nickname: BOT_NAMES[index], type: "bot",
          color: BOT_COLORS[index % BOT_COLORS.length], x: x, y: y, angle: angle, mass: 24
        )
      end

      {
        "id" => room_id,
        "user_id" => user_id,
        "nickname" => nickname,
        "map" => MAP,
        "tick" => 0,
        "last_input_sequence" => -1,
        "status" => "running",
        "is_dead" => false,
        "started_at" => Time.current.iso8601,
        "snakes" => [player, *bots].map(&:to_h),
        "foods" => Array.new(FOOD_COUNT) { Food.spawn(MAP) },
        "death_result" => nil,
        "result_enqueued" => false
      }
    end

    def self.tick!(state)
      return { finished: true } unless state["status"] == "running"

      state["tick"] = state.fetch("tick", 0).to_i + 1
      map = state.fetch("map")
      foods = state.fetch("foods")
      snakes = state.fetch("snakes").map do |attributes|
        attributes["type"] == "bot" ? Bot.new(attributes) : Snake.new(attributes)
      end

      respawn_bots!(snakes, state.fetch("tick"), map)
      snakes.each do |snake|
        next unless snake.alive

        snake.choose_direction!(foods, map, snakes) if snake.is_a?(Bot)
        snake.move!
      end

      consume_food!(snakes, foods, map)
      resolve_collisions!(snakes, state.fetch("tick"), map, foods)

      player = snakes.find { |snake| snake.type == "player" }
      if player && !player.alive
        state["status"] = "finished"
        state["is_dead"] = true
        state["death_result"] ||= {
          "game_uid" => state.fetch("id"),
          "score" => player.score,
          "kills" => player.kills,
          "max_mass" => player.max_mass,
          "mass" => player.mass,
          "played_at" => Time.current.iso8601
        }
      end

      state["snakes"] = snakes.map(&:to_h)
      state["foods"] = foods
      { finished: state["status"] != "running" }
    end

    def self.respawn_bots!(snakes, tick, map)
      snakes.each do |snake|
        next unless snake.is_a?(Bot) && !snake.alive && snake.respawn_at_tick && snake.respawn_at_tick <= tick

        x = rand(240.0..(map.fetch("width") - 240.0))
        y = rand(240.0..(map.fetch("height") - 240.0))
        angle = rand * Math::PI * 2
        snake.respawn!(x: x, y: y, angle: angle)
      end
    end

    def self.consume_food!(snakes, foods, map)
      consumed = 0
      foods.delete_if do |food|
        eater = snakes.find do |snake|
          next false unless snake.alive

          dx = snake.head.fetch("x") - food.fetch("x")
          dy = snake.head.fetch("y") - food.fetch("y")
          (dx * dx) + (dy * dy) <= 24 * 24
        end
        next false unless eater

        eater.collect!(food.fetch("value", Food::VALUE))
        consumed += 1
        true
      end

      consumed.times { foods << Food.spawn(map) if foods.length < FOOD_COUNT }
    end

    def self.resolve_collisions!(snakes, tick, map, foods)
      snakes.each do |snake|
        next unless snake.alive

        head = snake.head
        outside = head.fetch("x") < Snake::RADIUS || head.fetch("y") < Snake::RADIUS ||
                  head.fetch("x") > map.fetch("width") - Snake::RADIUS ||
                  head.fetch("y") > map.fetch("height") - Snake::RADIUS

        if outside
          kill_snake!(snake, tick, foods)
          next
        end

        owner = snakes.find do |other|
          next false if other.id == snake.id || !other.alive

          other.body.drop(1).any? do |segment|
            dx = head.fetch("x") - segment.fetch("x")
            dy = head.fetch("y") - segment.fetch("y")
            (dx * dx) + (dy * dy) <= (Snake::RADIUS * 1.8)**2
          end
        end

        next unless owner

        kill_snake!(snake, tick, foods)
        owner.add_kill!
      end
    end

    def self.kill_snake!(snake, tick, foods)
      return unless snake.alive

      # Тело превращается в ценную еду до очистки модели умершей змейки.
      drop_snake_food!(snake, foods)
      respawn_at = snake.type == "bot" ? tick + BOT_RESPAWN_TICKS : nil
      snake.kill!(respawn_at_tick: respawn_at)
    end

    def self.drop_snake_food!(snake, foods)
      available_slots = [MAX_FOOD_COUNT - foods.length, 0].max
      drops = snake.body.each_with_index.filter_map do |point, index|
        Food.death_drop(point) if (index % DEATH_DROP_STRIDE).zero?
      end
      foods.concat(drops.first(available_slots))
    end

    private_class_method :respawn_bots!, :consume_food!, :resolve_collisions!, :kill_snake!, :drop_snake_food!
  end
end
