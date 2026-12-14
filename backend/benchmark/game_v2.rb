require_relative "../app/services/game_v2/arena"

steps = 100_000
arena = GameV2::Arena.new
angles = Array.new(256) { |i| 2.5 * Math.sin(i * Math::PI / 128) }
run = lambda do |count|
  count.times do |index|
    arena.snake.target_angle = angles[index % angles.size]
    arena.step!
  end
end

puts RUBY_DESCRIPTION
run.call(10_000)
times = Array.new(5) do
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  run.call(steps)
  (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1_000_000 / steps
end
puts "Average microseconds per step (#{steps} steps per run): #{times.map { |time| time.round(3) }.join(', ')}"
puts "Median: #{times.sort[2].round(3)} us"
