require "test_helper"

class ApiV2GameFlowTest < ActionDispatch::IntegrationTest
  setup do
    skip "Set GAME_V2_REDIS_TEST_URL to run against Redis" unless ENV["GAME_V2_REDIS_TEST_URL"]

    @redis = GameV2::RedisStore.connection(ENV.fetch("GAME_V2_REDIS_TEST_URL"))
    @prefix = "game_v2:test:#{SecureRandom.uuid}:"
    @store = GameV2::RedisStore.new(redis: @redis, prefix: @prefix)
    @owner = create_user
    @headers = auth_headers_for(@owner)
  end

  teardown do
    if @redis
      @redis.scan_each(match: "#{@prefix}*") { |key| @redis.del(key) }
      @redis.close
    end
  end

  test "authenticates, starts once, validates input and protects ended rooms" do
    GameV2::RedisStore.stub(:shared, @store) do
      post "/api/v2/game/start"
      assert_response :unauthorized
      post "/api/v2/game/start", headers: @headers
      assert_response :service_unavailable
      assert @store.acquire("runner")
      skin = Skin.create!(name: "Sky", color: "#38bdf8", price: 2)
      @owner.skins << skin
      @owner.update!(active_skin: skin)
      id = start_room
      assert_equal skin.color, response.parsed_body["skin_color"]
      post "/api/v2/game/start", headers: @headers
      assert_response :ok
      assert_equal id, response.parsed_body.fetch("room_id")

      path = "/api/v2/game/#{id}"
      get "#{path}/state", headers: @headers
      assert_response :no_content
      post "#{path}/input", headers: @headers, params: { angle: 1.0, sequence: 1.5 }, as: :json
      assert_response :unprocessable_entity
      post "#{path}/input", headers: @headers, params: { angle: 1.0, sequence: 9 }, as: :json
      assert_response :no_content
      post "#{path}/input", headers: @headers, params: { angle: 2.0, sequence: 9 }, as: :json
      assert_response :conflict
      assert_equal [[id, "1.0", "9", 0]], @store.rooms("runner")

      snapshot = { tick: 20, time_ms: 1000, ack_sequence: 9 }
      @store.publish("runner", [[id, 20, snapshot.to_json]])
      get "#{path}/state", headers: @headers, params: { after_tick: "bad" }
      assert_response :unprocessable_entity
      get "#{path}/state", headers: @headers, params: { after_tick: 19 }
      assert_response :ok
      assert_equal snapshot.stringify_keys, response.parsed_body
      get "#{path}/state", headers: @headers, params: { after_tick: 20 }
      assert_response :no_content

      other_headers = auth_headers_for(create_user(email: "other@example.test", nickname: "Other"))
      get "#{path}/state", headers: other_headers
      assert_response :not_found
      post "#{path}/input", headers: other_headers, params: { angle: 1, sequence: 10 }
      assert_response :not_found
      post "#{path}/leave", headers: other_headers
      assert_response :not_found

      post "#{path}/leave", headers: @headers
      assert_response :no_content
      post "#{path}/leave", headers: @headers
      assert_response :no_content
      get "#{path}/state", headers: @headers
      assert_response :gone
      @store.publish("runner", [[id, 21, "{}"]])
      assert_nil @redis.hget("#{@prefix}room:#{id}", "snapshot")
      assert_empty @store.rooms("runner")
      refute_equal id, start_room
    end
  end

  test "fences an old runner and prunes missing rooms" do
    assert @store.acquire("old")
    refute @store.acquire("new")
    _, id = @store.start(@owner.id)
    assert_operator @redis.ttl("#{@prefix}room:#{id}"), :>, 0
    @store.release("old")
    assert @store.acquire("new")
    assert_raises(GameV2::RedisStore::LeaseLost) { @store.publish("old", [[id, 1, "{}"]]) }
    @store.release("old")
    assert_equal ["ended"], @store.state(@owner.id, id, -1)

    _, replacement = @store.start(@owner.id)
    refute_equal id, replacement
    @redis.del("#{@prefix}room:#{replacement}")
    assert_empty @store.rooms("new")
    assert_equal 0, @redis.zcard("#{@prefix}active")
  end

  test "large snapshots survive a compressed round trip with their exact UTF-8 bytes" do
    assert @store.acquire("runner")
    _, id = @store.start(@owner.id)
    json = JSON.generate(name: "Бот", body: Array.new(1500) { |i| [i, i * 2] })
    assert_operator json.bytesize, :>, GameV2::RedisStore::COMPRESS_FROM
    @store.publish("runner", [[id, 1, json]])
    assert_equal ["ok", json], @store.state(@owner.id, id, 0)
    assert_equal ["empty"], @store.state(@owner.id, id, 1)
  end

  test "concurrent commands preserve the highest sequence and its angle" do
    assert @store.acquire("runner")
    _, id = @store.start(@owner.id)
    owner_id = @owner.id
    gate = Queue.new
    workers = [5, 6].map do |sequence|
      Thread.new do
        redis = Redis.new(url: ENV.fetch("GAME_V2_REDIS_TEST_URL"))
        store = GameV2::RedisStore.new(redis: redis, prefix: @prefix)
        gate.pop
        store.input(owner_id, id, sequence, sequence)
      ensure
        redis&.close
      end
    end
    workers.size.times { gate << true }
    results = workers.map(&:value)
    assert_equal "ok", results.last
    assert_equal [[id, "6", "6", 0]], @store.rooms("runner")
    assert_equal "stale", @store.input(owner_id, id, 0, 5)
  end

  test "runner steps and releases its lease on shutdown" do
    now = 0
    scheduler = GameV2::Scheduler.new(clock: -> { now }, wait: ->(deadline) { now = deadline })
    runner = GameV2::Runner.new(store: @store, scheduler: scheduler)
    calls = 0
    assert runner.run {
      calls += 1
      case calls
      when 1
        _, @room = @store.start(@owner.id)
        @store.input(@owner.id, @room, Math::PI / 2, 1)
        false
      else
        status, json = @store.state(@owner.id, @room, 0)
        assert_equal "ok", status
        snapshot = JSON.parse(json)
        assert_equal 1, snapshot.fetch("ack_sequence")
        assert_operator snapshot.fetch("snake").fetch("body").first.last, :>, 1200
        true
      end
    }
    assert @store.acquire("replacement")
    assert_equal ["ended"], @store.state(@owner.id, @room, -1)
  end

  test "boost expires and stale commands cannot reapply it" do
    assert @store.acquire("runner")
    _, id = @store.start(@owner.id)
    assert_equal "ok", @store.input(@owner.id, id, 0, 1, boost: true)
    assert_equal 1, @store.rooms("runner").first.last
    sleep((GameV2::Config::BOOST_TIMEOUT_MS + 50) / 1000.0)
    assert_equal 0, @store.rooms("runner").first.last
    assert_equal "stale", @store.input(@owner.id, id, 0, 1, boost: true)
    assert_equal 0, @store.rooms("runner").first.last
    assert_equal "ok", @store.input(@owner.id, id, 0, 2, boost: true)
    assert_equal "ok", @store.input(@owner.id, id, 0, 3)
    assert_equal 0, @store.rooms("runner").first.last
  end

  test "a terminal snapshot remains readable and a new match starts clean" do
    assert @store.acquire("runner")
    GameV2::RedisStore.stub(:shared, @store) do
      first = start_room
      state = { room_id: first, tick: 20, score: 9, death_reason: "wall" }
      @store.publish("runner", [[first, 20, state.to_json, true]])
      assert_empty @store.rooms("runner")
      get "/api/v2/game/#{first}/state", params: { after_tick: 19 }, headers: @headers
      assert_response :ok
      assert_equal state.stringify_keys, response.parsed_body
      post "/api/v2/game/#{first}/input", params: { angle: 0, sequence: 90 }, headers: @headers
      assert_response :gone
      second = start_room
      refute_equal first, second
      assert_equal [[second, "0", "-1", 0]], @store.rooms("runner")
      post "/api/v2/game/#{first}/leave", headers: @headers
      assert_response :no_content
      post "/api/v2/game/start", headers: @headers
      assert_response :ok
      assert_equal second, response.parsed_body.fetch("room_id")
    end
  end

  test "runner results survive a worker failure, update the profile and stay private" do
    player = GameV2::Snake.new(x: 3186, y: 1200)
    12.times { player.eat! }
    arena = GameV2::Arena.new(snakes: [player], food_count: 0)
    now = 0
    scheduler = GameV2::Scheduler.new(clock: -> { now }, wait: ->(deadline) { now = deadline })
    runner = GameV2::Runner.new(store: @store, scheduler: scheduler)
    calls = 0
    id = nil
    GameV2::Arena.stub(:new, arena) do
      runner.run do
        calls += 1
        _, id = @store.start(@owner.id) if calls == 1
        calls > 1
      end
    end
    worker = GameV2::ResultsWorker.new(store: @store)
    path = "/api/v2/game/#{id}/result"
    GameV2::RedisStore.stub(:shared, @store) do
      get "/api/v2/game/#{id}/state", headers: @headers
      assert_response :ok
      assert_equal 44, response.parsed_body.fetch("result").fetch("max_mass")
      get path, headers: @headers
      assert_response :accepted
      other = create_user(email: "other@example.test", nickname: "Other")
      get path, headers: auth_headers_for(other)
      assert_response :not_found

      post "/api/v2/game/#{id}/leave", headers: @headers
      assert_response :no_content
      failure = ->(*) { raise ActiveRecord::ConnectionNotEstablished }
      RecordMatchJob.stub(:perform_now, failure) { worker.drain }
      assert @store.pending_result?(@owner.id, id)
      assert_not @owner.matches.exists?
      2.times { worker.drain }
      assert_not @store.pending_result?(@owner.id, id)

      get path, headers: @headers
      assert_response :ok
      assert_equal [12, 0, 44, 1, 1], response.parsed_body.values_at("score", "kills", "max_mass", "xp_earned", "coins_earned")
      get "/api/v1/profile", headers: @headers
      assert_response :ok
      assert_equal [1, 1, 1], response.parsed_body.fetch("user").values_at("xp", "coins", "level")
      assert_equal 1, response.parsed_body.fetch("statistics").fetch("games_played")
      assert_equal 12, response.parsed_body.fetch("recent_matches").sole.fetch("score")
      get path, headers: auth_headers_for(other)
      assert_response :not_found
    end
  end

  test "leaving or losing the runner cannot queue a technical result" do
    assert @store.acquire("runner")
    _, id = @store.start(@owner.id)
    assert_equal "ok", @store.leave(@owner.id, id)
    @store.publish("runner", [[id, 1, "{}", true, { game_uid: id }]])
    assert_not @store.pending_result?(@owner.id, id)
    _, abandoned = @store.start(@owner.id)
    @store.release("runner")
    assert_equal ["ended"], @store.state(@owner.id, abandoned, 0)
    assert_not @store.pending_result?(@owner.id, abandoned)
  end

  private

  def start_room
    post "/api/v2/game/start", headers: @headers
    assert_response :created
    response.parsed_body.fetch("room_id")
  end
end
