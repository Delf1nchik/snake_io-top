require "concurrent-ruby"
require "securerandom"

module Game
  class Room
    attr_reader :id, :user_id, :nickname

    def initialize(id:, user_id:, nickname:)
      @id = id
      @user_id = user_id
      @nickname = nickname
      @owner_token = SecureRandom.hex(16)
      @start_mutex = Mutex.new
      @timer_task = nil
    end

    def self.from_state(state)
      new(id: state.fetch("id"), user_id: state.fetch("user_id"), nickname: state.fetch("nickname"))
    end

    def start!
      @start_mutex.synchronize do
        return self if @timer_task&.running?

        @timer_task = Concurrent::TimerTask.new(
          execution_interval: GameLoop::TICK_SECONDS,
          interval_type: :fixed_rate
        ) do |task|
          Rails.application.executor.wrap do
            begin
              finished = tick_once
              if finished
                task.shutdown
                Store.release_lease(id, @owner_token)
                RoomRegistry.unregister(id, self)
              end
            rescue StandardError => error
              Rails.logger.error("Ошибка игрового тика #{id}: #{error.class}: #{error.message}")
            end
          end
        end.execute
      end

      self
    end

    def stop!
      task = @start_mutex.synchronize do
        current = @timer_task
        @timer_task = nil
        current
      end
      task&.shutdown
      Store.release_lease(id, @owner_token)
    end

    def snapshot
      Store.read_room(id)
    end

    def self.apply_input(room_id, angle:, boost:)
      Store.with_room_state(room_id) do |state|
        next :missing unless state
        next :finished unless state["status"] == "running"

        index = state.fetch("snakes").index { |snake| snake["type"] == "player" }
        next :missing unless index

        player = Snake.new(state.fetch("snakes")[index])
        player.set_input!(angle: angle, boost: boost)
        state["snakes"][index] = player.to_h
        :ok
      end || :busy
    end

    private

    def tick_once
      result = Store.with_room_state(id, lease_owner: @owner_token) do |state|
        GameLoop.tick!(state) if state["status"] == "running"

        if state["death_result"] && !state["result_enqueued"]
          RecordMatchJob.perform_later(user_id, state["death_result"])
          state["result_enqueued"] = true
        end

        { finished: state["status"] != "running" }
      end

      # Конкурирующий ввод может кратковременно занять Redis-lock; в таком случае
      # пропускаем тик, но не завершаем всю игровую комнату.
      return false if result == :busy

      result.nil? || result == :missing || result == :lease_lost || result.fetch(:finished)
    end
  end
end
