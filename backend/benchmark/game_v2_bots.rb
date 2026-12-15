require_relative "../app/services/game_v2/arena"
require "json"

def clock
  Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

def percentiles(samples)
  sorted = samples.sort
  [50, 95, 99].map { |p| sorted[(samples.size * p / 100.0).ceil - 1].round(3) }
end

def measure(count, scenario, steps)
  random = Random.new(81)
  arena = nil
  samples = []
  ai = []
  json = []
  physics = []
  deaths = 0
  steps.times do |index|
    if !arena || !arena.snake.alive?
      arena = GameV2::Arena.new(bot_count: count, random: random)
      if scenario == :long
        arena.snakes.each do |snake|
          snake.eat!(GameV2::Config::MAX_MASS, points: 0)
          # Четыре полных оборота возвращают голову к месту появления.
          # Хвост успевает вырасти до предела до начала измерения.
          560.times do |i|
            snake.target_angle = (i + 1) * Math::PI / 70
            snake.step!
          end
        end
      end
    end
    if scenario == :crowded && (index % 80).zero?
      arena.bots.each_with_index do |bot, i|
        next unless bot.snake&.alive?

        bot.snake.send(:initialize, x: 900 + (i % 5) * 145, y: 900 + (i / 5) * 36)
      end
    end
    if scenario == :respawn && (index % 65).zero?
      arena.bots.each_with_index do |bot, i|
        bot.snake.send(:initialize, x: 3187, y: 100 + i * 100) if bot.snake&.alive?
      end
    end

    arena.snake.target_angle = index * 0.11
    before = clock
    arena.step!
    simulated = clock
    JSON.generate(food: arena.food, bots: arena.bots.filter_map(&:snapshot), radius: arena.snake.radius,
      body: arena.snake.body.map { |point| [point.x.round(2), point.y.round(2)] })
    finished = clock
    samples << (finished - before) * 1000
    ai << arena.ai_seconds * 1000
    physics << (simulated - before - arena.ai_seconds) * 1000
    json << (finished - simulated) * 1000
    deaths += arena.bots.count { |bot| bot.respawn_at == arena.tick + GameV2::Config::RESPAWN_TICKS }
  end
  puts JSON.generate(bots: count, scenario: scenario, steps: steps, deaths: deaths,
    compute: percentiles(samples), physics: percentiles(physics), ai: percentiles(ai), json: percentiles(json))
end

[1, 5, 12, 20].each { |count| measure(count, :normal, 600) }
[:long, :crowded, :respawn].each { |scenario| measure(20, scenario, 400) }
measure(20, :sustained, 3600)
