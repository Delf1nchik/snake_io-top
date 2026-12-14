require "json"
require "net/http"

base = URI(ENV.fetch("GAME_V2_HTTP_URL", "http://127.0.0.1:3000"))
token = ENV.fetch("GAME_V2_TOKEN")
seconds = Float(ENV.fetch("GAME_V2_BENCH_SECONDS", "35"))
abort "Run for at least 30 seconds" unless seconds.finite? && seconds >= 30

def clock
  Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

def percentiles(values)
  sorted = values.sort
  [50, 95].to_h { |p| [:"p#{p}", sorted.fetch((sorted.size * p / 100.0).ceil - 1).round(3)] }
end

Net::HTTP.start(base.host, base.port, nil, use_ssl: base.scheme == "https",
  open_timeout: 2, read_timeout: 3) do |http|
  request = lambda do |method, path, body = nil|
    headers = { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }
    http.send_request(method, path, body&.to_json, headers)
  end

  response = request.call("POST", "/api/v2/game/start")
  abort "Expected a new benchmark room, got HTTP #{response.code}" unless response.code == "201"

  room = "/api/v2/game/#{JSON.parse(response.body).fetch("room_id")}"
  begin
    initial = nil
    deadline = clock + 3
    until clock > deadline
      response = request.call("GET", "#{room}/state")
      if response.code == "200"
        initial = JSON.parse(response.body)
        break
      end
      abort "State HTTP #{response.code}" unless response.code == "204"
      sleep 0.02
    end
    abort "No initial snapshot" unless initial

    tick = initial.fetch("tick")
    first_y = initial.fetch("snake").fetch("body").first.last
    input_rtts = []
    poll_rtts = []
    sizes = []
    steered = false
    started = clock
    # Управление и опрос идут независимо, каждый через одно постоянное соединение.
    inputs = Thread.new do
      Net::HTTP.start(base.host, base.port, nil, use_ssl: base.scheme == "https",
        open_timeout: 2, read_timeout: 3) do |client|
        sequence = 0
        while clock - started < seconds
          now = clock
          body = {angle: Math::PI / 2 + sequence * 0.02, sequence: sequence}
          reply = client.post("#{room}/input", body.to_json,
            "Authorization" => "Bearer #{token}", "Content-Type" => "application/json")
          raise "Input HTTP #{reply.code}" unless reply.code == "204"
          input_rtts << (clock - now) * 1000
          sequence += 1
          sleep [now + 0.25 - clock, 0].max
        end
      end
    end
    next_poll = started
    while clock - started < seconds
      polled = clock
      response = request.call("GET", "#{room}/state?after_tick=#{tick}")
      poll_rtts << (clock - polled) * 1000
      case response.code
      when "200"
        snapshot = JSON.parse(response.body)
        tick = snapshot.fetch("tick")
        sizes << response.body.bytesize
        y = snapshot.fetch("snake").fetch("body").first.last
        steered ||= snapshot.fetch("ack_sequence") >= 0 && (y - first_y).abs > 5
      when "204"
      else
        abort "State HTTP #{response.code}"
      end

      next_poll = polled + 0.025
      sleep [next_poll - clock, 0].max
    end
    elapsed = clock - started
    inputs.value
    abort "No acknowledged steering observed" unless steered

    puts JSON.pretty_generate(seconds: elapsed.round(3), ticks: tick - initial.fetch("tick"),
      simulation_hz: ((tick - initial.fetch("tick")) / elapsed).round(3),
      unique_snapshots: sizes.size, snapshots_hz: (sizes.size / elapsed).round(3),
      poll_rtt_ms: percentiles(poll_rtts), input_rtt_ms: percentiles(input_rtts),
      snapshot_bytes: percentiles(sizes).merge(min: sizes.min, max: sizes.max),
      steering_verified: steered)
  ensure
    inputs&.kill
    request.call("POST", "#{room}/leave")
  end
end
