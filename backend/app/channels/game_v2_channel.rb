require "base64"

class GameV2Channel < ApplicationCable::Channel
  WINDOW = 4

  periodically :keep_alive, every: 15.seconds
  rescue_from Redis::BaseError, with: :retry_connection

  # Клиент вызывает sync после confirm_subscription. В этот момент Redis
  # уже слушает канал, поэтому между чтением и подпиской нет окна потери.
  def sync
    return expire_session if connection.session_expired?

    status, json = store.state(current_user.id, @room, -1)
    return if status == "empty"
    return transmit({ error: "closed" }) unless status == "ok"

    snapshot = JSON.parse(json)
    offer(snapshot.fetch("tick"), json)
    saved_result if snapshot["death_reason"]
  end

  def input(data)
    return expire_session if connection.session_expired?

    sequence = data["sequence"]
    angle = data["angle"]
    boost = data.fetch("boost", false)
    unless sequence.is_a?(Integer) && sequence.between?(0, GameV2::RedisStore::MAX_SEQUENCE) &&
        angle.is_a?(Numeric) && angle.to_f.finite? && [true, false].include?(boost)
      return transmit({ error: "invalid" })
    end

    status = store.input(current_user.id, @room, angle.to_f, sequence, boost: boost)
    # Команда может пересечься в пути с последним снимком.
    return sync if status == "ended"

    transmit({ error: status }) unless status == "ok"
  end

  def ack(data)
    tick = data["tick"]
    @lock.synchronize do
      return unless @sent.include?(tick)

      @sent.delete_if { |value| value <= tick }
      flush_latest
    end
  end

  private

  def subscribed
    @room = params[:room_id]
    return reject unless @room.is_a?(String) && GameV2::RedisStore::ROOM_ID.match?(@room)
    return reject unless valid_session? && accessible?

    @lock = Mutex.new
    @sent = []
    @latest = 0
    stream_from store.stream(@room) do |message|
      receive_event(message) unless unsubscribed?
    end
  rescue Redis::BaseError
    retry_connection
  end

  def store
    GameV2::RedisStore.shared
  end

  def valid_session?
    !connection.session_expired? && User.exists?(id: current_user.id, session_version: current_user.session_version)
  end

  def accessible?
    # Проверяем владельца и продлеваем TTL, не загружая тело снимка.
    store.state(current_user.id, @room, GameV2::RedisStore::MAX_SEQUENCE).first == "empty"
  end

  def keep_alive
    return if unsubscribed? || !@lock
    return expire_session unless valid_session?

    transmit({ error: "closed" }) unless accessible?
  end

  def retry_connection(_error = nil)
    connection.close(reconnect: true)
  end

  def expire_session
    connection.close(reason: "unauthorized", reconnect: false)
  end

  def receive_event(message)
    return expire_session if connection.session_expired?
    return saved_result if message == "saved"

    tick, payload = message.b.split(":", 2)
    offer(tick.to_i, payload)
  end

  def saved_result
    match = current_user.matches.find_by(game_uid: @room)
    transmit({ saved: match.summary }) if match
  end

  # Обработчики Cable могут завершаться не по порядку. Для медленной
  # вкладки держим только последний ожидающий кадр, включая финальный.
  def offer(tick, payload)
    @lock.synchronize do
      return if tick <= @latest

      @latest = tick
      @pending = payload
      flush_latest
    end
  end

  def flush_latest
    return unless @pending && @sent.size < WINDOW

    # Бинарный zlib передаём через JSON Action Cable без распаковки в Rails.
    if @pending.start_with?(GameV2::RedisStore::COMPRESSED)
      transmit({ deflate: Base64.strict_encode64(@pending.byteslice(GameV2::RedisStore::COMPRESSED.bytesize..)) })
    else
      transmit({ snapshot: @pending.force_encoding("UTF-8") })
    end
    @sent << @latest
    @pending = nil
  end
end
