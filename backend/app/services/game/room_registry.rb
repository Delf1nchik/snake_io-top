require "securerandom"

module Game
  class RoomRegistry
    @mutex = Mutex.new
    @rooms = {}

    class << self
      def start_for(user)
        room = Room.new(id: SecureRandom.uuid, user_id: user.id, nickname: user.nickname)
        state = GameLoop.initial_state(room_id: room.id, user_id: user.id, nickname: user.nickname)
        previous_room = nil

        result = Store.with_user_lock(user.id) do
          previous_id = Store.active_room_id(user.id)
          if previous_id && Store.read_room(previous_id)
            marked = Store.with_room_state(previous_id) do |previous_state|
              previous_state["status"] = "abandoned" if previous_state["status"] == "running"
              true
            end
            raise Store::UnavailableError, "Не удалось завершить предыдущую комнату" unless marked == true

            previous_room = detach(previous_id)
          end

          Store.write_room(room.id, user.id, state)
          true
        end
        raise Store::UnavailableError, "Не удалось создать игровую комнату" unless result

        previous_room&.stop!
        register(room)
        room.start!
      end

      def snapshot_for(user_id)
        room_id = Store.active_room_id(user_id)
        return unless room_id

        state = Store.read_room(room_id)
        return unless state

        ensure_started(room_id, state) if state["status"] == "running"
        { room_id: room_id, state: state }
      end

      def ensure_started(room_id, state = Store.read_room(room_id))
        return unless state && state["status"] == "running"

        existing = mutex.synchronize { rooms[room_id] }
        return existing if existing
        return if Store.lease_owner(room_id)

        room = Room.from_state(state)
        should_start = false
        mutex.synchronize do
          existing = rooms[room_id]
          unless existing
            rooms[room_id] = room
            should_start = true
          end
        end

        should_start ? room.start! : mutex.synchronize { rooms[room_id] }
      end

      def unregister(room_id, room)
        mutex.synchronize { rooms.delete(room_id) if rooms[room_id].equal?(room) }
      end

      def stop_all
        active_rooms = mutex.synchronize do
          current = rooms.values
          rooms.clear
          current
        end
        active_rooms.each(&:stop!)
      end

      private

      def register(room)
        old_room = mutex.synchronize { rooms[room.id] }
        old_room&.stop!
        mutex.synchronize { rooms[room.id] = room }
      end

      def detach(room_id)
        mutex.synchronize { rooms.delete(room_id) }
      end

      def mutex
        @mutex
      end

      def rooms
        @rooms
      end
    end
  end
end
