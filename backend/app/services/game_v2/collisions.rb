require_relative "snake"
require_relative "swept_contact"

module GameV2
  class Collisions
    RADIUS = Config::BODY_RADIUS
    CONTACT = 2 * RADIUS
    CELL = Config::COLLISION_CELL_SIZE
    SIMULTANEOUS = 1e-7
    PRIORITY = { head_collision: 0, wall: 1, body_collision: 2 }.freeze

    def initialize(previous)
      @previous = previous
      @order = previous.keys.each_with_index.to_h
      @grid = Hash.new { |hash, cell| hash[cell] = [] }
      previous.each_key do |snake|
        head = motion(snake, 0)
        index([snake, :head_collision, head, head])
        (0...[snake.body.size, previous.fetch(snake).size].max - 1).each do |i|
          index([snake, :body_collision, motion(snake, i), motion(snake, i + 1)])
        end
      end
    end

    def resolve(&on_kill)
      impacts = []
      @previous.each_key do |snake|
        head = motion(snake, 0)
        search = bounds(head, CONTACT)
        if (time = wall_impact(head))
          impacts << [time, :wall, snake, nil]
        end
        cells(search).flat_map { |cell| @grid.fetch(cell, []) }.uniq.each do |other, reason, a, b, rect|
          next if snake.equal?(other)
          next unless overlap?(search, rect)

          if reason == :head_collision
            next if @order[snake] > @order[other]

            time = SweptContact.circle(SweptContact.relative(head, a), CONTACT)
          else
            time = SweptContact.capsule(SweptContact.relative(head, a), SweptContact.relative(head, b), CONTACT)
          end
          impacts << [time, reason, snake, other] if time
        end
      end
      resolve_impacts(impacts, &on_kill)
    end

    private

    def motion(snake, i)
      before = @previous.fetch(snake)
      point = snake.body.fetch(i, snake.body.last)
      [before.fetch(i, before.last), [point.x, point.y]]
    end

    def resolve_impacts(impacts)
      deaths = {}
      impacts.sort_by!(&:first)
      cursor = 0
      while cursor < impacts.size
        start = impacts[cursor][0]
        group = []
        while cursor < impacts.size && impacts[cursor][0] - start <= SIMULTANEOUS
          _, reason, attacker, other = impacts[cursor]
          cursor += 1
          next if deaths.key?(attacker) || deaths.key?(other)

          group << [reason, attacker, other]
        end
        # Сначала собираем все контакты одного момента, затем применяем гибель.
        # Иначе очередность обхода изменила бы исход при одновременных ударах.
        group.sort_by { |reason, _, _| PRIORITY.fetch(reason) }.each do |reason, attacker, other|
          unless deaths.key?(attacker)
            deaths[attacker] = reason
            yield other if block_given? && reason == :body_collision
          end
          deaths[other] ||= reason if reason == :head_collision
        end
      end
      deaths
    end

    def wall_impact((start, finish))
      time = nil
      [Config::MAP_WIDTH, Config::MAP_HEIGHT].each_with_index do |extent, axis|
        from = start[axis]
        to = finish[axis]
        return 0.0 unless from.between?(RADIUS, extent - RADIUS)
        next if to.between?(RADIUS, extent - RADIUS)

        edge = to < RADIUS ? RADIUS : extent - RADIUS
        contact = (edge - from).fdiv(to - from)
        time = contact if !time || contact < time
      end
      time
    end

    def self.outside?(point)
      !point.x.between?(RADIUS, Config::MAP_WIDTH - RADIUS) ||
        !point.y.between?(RADIUS, Config::MAP_HEIGHT - RADIUS)
    end

    def index(entry)
      rect = bounds(entry[2] + entry[3], 0)
      entry << rect
      cells(rect).each { |cell| @grid[cell] << entry }
    end

    def bounds(points, margin)
      left, right = points.map(&:first).minmax
      top, bottom = points.map(&:last).minmax
      [left - margin, top - margin, right + margin, bottom + margin]
    end

    def overlap?((left, top, right, bottom), (other_left, other_top, other_right, other_bottom))
      left <= other_right && right >= other_left && top <= other_bottom && bottom >= other_top
    end

    def cells((left, top, right, bottom))
      (left.div(CELL)..right.div(CELL)).flat_map do |x|
        (top.div(CELL)..bottom.div(CELL)).map { |y| [x, y] }
      end
    end
  end
end
