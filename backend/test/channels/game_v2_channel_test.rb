require "test_helper"

class GameV2ChannelTest < ActionCable::Channel::TestCase
  include TestUsers

  setup do
    skip "Set GAME_V2_REDIS_TEST_URL" unless ENV["GAME_V2_REDIS_TEST_URL"]

    @redis = GameV2::RedisStore.connection(ENV.fetch("GAME_V2_REDIS_TEST_URL"))
    @prefix = "test:#{SecureRandom.uuid}:"
    @store = GameV2::RedisStore.new(redis: @redis, prefix: @prefix)
    @owner = create_user
    @store.acquire("runner")
    _, @room = @store.start(@owner.id)
    stub_connection(current_user: @owner, session_expired?: false)
  end

  teardown do
    if @redis
      @redis.scan_each(match: "#{@prefix}*") { |key| @redis.del(key) }
      @redis.close
    end
  end

  test "rejects a foreign room, expired session and invalid id" do
    GameV2::RedisStore.stub(:shared, @store) do
      _, foreign = @store.start(@owner.id + 1)
      assert subscribe(room_id: foreign).rejected?
      assert subscribe(room_id: "*").rejected?
      stub_connection(current_user: @owner, session_expired?: true)
      assert subscribe(room_id: @room).rejected?
      assert_no_streams
    end
  end

  test "sync reads the latest frame after subscription and unsubscribe clears streams" do
    in_room do
      assert_equal %w[ack input sync], GameV2Channel.action_methods.sort
      perform :sync
      assert_empty transmissions
      publish(1)
      publish(2)
      perform :sync
      perform :sync
      assert_equal 2, JSON.parse(transmissions.sole[:snapshot])["tick"]
      unsubscribe
      assert_no_streams
    end
  end

  test "heartbeat renews a quiet room without sending a frame and detects a lost runner" do
    in_room do
      key = "#{@prefix}room:#{@room}"
      @redis.expire(key, 5)
      subscription.send(:keep_alive)
      assert_operator @redis.ttl(key), :>, 5
      assert_empty transmissions
      @store.release("runner")
      subscription.send(:keep_alive)
      assert_equal "closed", transmissions.last[:error]
    end
  end

  test "accepts valid steering only and rejects stale sequence and malformed input" do
    in_room do
      perform :input, angle: 1, sequence: 4, boost: true
      assert_equal [[@room, "1.0", "4", 1]], @store.rooms("runner")
      perform :input, angle: 2, sequence: 3
      assert_equal "stale", transmissions.last[:error]
      [{ boost: "yes" }, { angle: nil }, { sequence: 1.5 }, { sequence: -1 },
        { sequence: 2**53 }, { angle: "NaN" }].each do |bad|
        perform :input, { angle: 1, sequence: 5 }.merge(bad)
        assert_equal "invalid", transmissions.last[:error]
      end
      assert_equal "4", @store.rooms("runner").sole[2]
      perform :input, angle: 2, sequence: 5, boost: false
      assert_equal [[@room, "2.0", "5", 0]], @store.rooms("runner")
    end
  end

  test "Lua publishes the same compressed snapshot on the prefixed Redis channel" do
    in_room do
      listener = Redis.new(url: ENV.fetch("GAME_V2_REDIS_TEST_URL"))
      topic = "#{ENV.fetch('CABLE_CHANNEL_PREFIX', 'backend_test')}:#{@store.stream(@room)}"
      listener.subscribe_with_timeout(3, topic) do |on|
        on.subscribe { publish(7, name: "Игрок" * 1000) }
        on.message do |_, payload|
          subscription.send(:receive_event, payload)
          listener.unsubscribe
        end
      end
      json = Zlib::Inflate.inflate(Base64.strict_decode64(transmissions.sole[:deflate]))
      assert_equal @store.state(@owner.id, @room, -1).last, json.force_encoding("UTF-8")
    ensure
      listener&.close
    end
  end

  test "slow peer retains only latest pending snapshot and ignores stale frames and forged acks" do
    in_room do
      1.upto(100) { |tick| subscription.send(:receive_event, "#{tick}:{\"tick\":#{tick}}") }
      subscription.send(:receive_event, '91:{}')
      perform :ack, tick: 999
      assert_equal GameV2Channel::WINDOW, transmissions.size
      perform :ack, tick: 2
      assert_equal 100, JSON.parse(transmissions.last[:snapshot])["tick"]
      assert_equal GameV2Channel::WINDOW + 1, transmissions.size
    end
  end

  test "reconnect recovers final frame and saved rewards once even without the notification" do
    in_room do
      unsubscribe
      result = { game_uid: @room, game_version: 2, score: 30, kills: 1, max_mass: 40, played_at: Time.now.utc.iso8601 }
      @store.publish("runner", [[@room, 22, { tick: 22, death_reason: "wall" }.to_json, true, result]])
      GameV2::ResultsWorker.new(store: @store).drain
      assert subscribe(room_id: @room).confirmed?
      perform :sync
      assert_equal "wall", JSON.parse(transmissions.first[:snapshot])["death_reason"]
      assert_equal 3, transmissions.last[:saved][:coins_earned]
      subscription.send(:receive_event, "saved")
      assert_equal 1, @owner.matches.count
      assert_equal [3, 3], [@owner.reload.xp, @owner.coins]
    end
  end

  private

  def publish(tick, **data)
    @store.publish("runner", [[@room, tick, data.merge(tick: tick).to_json]])
  end

  def in_room
    GameV2::RedisStore.stub(:shared, @store) do
      assert subscribe(room_id: @room).confirmed?
      assert_has_stream @store.stream(@room)
      yield
    end
  end
end
