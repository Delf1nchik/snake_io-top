require_relative "snake"

module GameV2
  class Collisions
    RADIUS = Config::BODY_RADIUS
    CONTACT = 2 * RADIUS
    CELL = Config::COLLISION_CELL_SIZE
    EPSILON = 0.01

    def initialize(previous)
      @previous = previous
      @grid = Hash.new { |hash, cell| hash[cell] = [] }
      previous.each_key do |snake|
        head = motion(snake, 0)
        index([snake, :head_collision, head, head])
        (1...[snake.body.size, previous.fetch(snake).size].max - 1).each do |i|
          index([snake, :body_collision, motion(snake, i), motion(snake, i + 1)])
        end
      end
    end

    def resolve
      deaths = @previous.keys.filter_map { |snake| [snake, :wall] if self.class.outside?(snake.head) }.to_h
      @previous.each_key do |snake|
        head = motion(snake, 0)
        cells(head, CONTACT).flat_map { |cell| @grid.fetch(cell, []) }.uniq.each do |other, reason, a, b|
          next if snake.equal?(other)
          next if reason == :body_collision && deaths.key?(snake)

          if reason == :head_collision
            relative = head.zip(a).map { |p, q| [p[0] - q[0], p[1] - q[1]] }
            next if distance_to_segment([0, 0], *relative) > CONTACT

            deaths[snake] = deaths[other] = :head_collision
          elsif touches_body?(head, a, b)
            deaths[snake] = :body_collision
          end
        end
      end
      deaths
    end

    private

    def motion(snake, i)
      before = @previous.fetch(snake)
      point = snake.body.fetch(i, snake.body.last)
      [before.fetch(i, before.last), [point.x, point.y]]
    end

    def self.outside?(point)
      !point.x.between?(RADIUS, Config::MAP_WIDTH - RADIUS) ||
        !point.y.between?(RADIUS, Config::MAP_HEIGHT - RADIUS)
    end

    def index(entry)
      cells(entry[2] + entry[3], 0).each { |cell| @grid[cell] << entry }
    end

    def cells(points, margin)
      left, right = points.map(&:first).minmax
      top, bottom = points.map(&:last).minmax
      ((left - margin).div(CELL)..(right + margin).div(CELL)).flat_map do |x|
        ((top - margin).div(CELL)..(bottom + margin).div(CELL)).map { |y| [x, y] }
      end
    end

    def touches_body?(head, a, b)
      speed = movement(head) + [movement(a), movement(b)].max
      # Ищем контакт в один и тот же момент тика. По максимальной скорости
      # отсекаем интервалы, где расстояние не может уменьшиться до суммы радиусов.
      intervals = [[0.0, 1.0]]
      until intervals.empty?
        left, right = intervals.pop
        mid = (left + right) / 2
        distance = distance_to_segment(at(head, mid), at(a, mid), at(b, mid))
        uncertainty = speed * (right - left) / 2
        next if distance - uncertainty > CONTACT
        return true if distance <= CONTACT || uncertainty <= EPSILON

        intervals << [left, mid] << [mid, right]
      end
      false
    end

    def at((a, b), t)
      [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]
    end

    def movement((a, b))
      Math.hypot(b[0] - a[0], b[1] - a[1])
    end

    def distance_to_segment((x, y), (ax, ay), (bx, by))
      dx, dy = bx - ax, by - ay
      squared = dx * dx + dy * dy
      t = squared.zero? ? 0 : (((x - ax) * dx + (y - ay) * dy) / squared).clamp(0, 1)
      Math.hypot(x - ax - t * dx, y - ay - t * dy)
    end
  end
end
