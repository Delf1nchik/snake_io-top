module GameV2
  module SweptContact
    module_function

    ROOT_EPSILON = 1e-12

    def relative(head, point)
      head.zip(point).map { |(hx, hy), (px, py)| [px - hx, py - hy] }
    end

    def circle((start, finish), radius)
      c = dot(start, start) - radius * radius
      return 0.0 if c <= 0

      velocity = subtract(finish, start)
      a = dot(velocity, velocity)
      b = dot(start, velocity)
      discriminant = b * b - a * c
      # При точном касании вычитание почти равных чисел может дать
      # отрицательную погрешность в несколько единиц последнего разряда.
      return if b >= 0 || discriminant < -Float::EPSILON * 8 * (b * b + a * c)

      time = c / (Math.sqrt([0.0, discriminant].max) - b)
      time if time <= 1
    end

    def capsule(a, b, radius)
      radius_squared = radius * radius
      return 0.0 if distance_squared(a[0], b[0]) <= radius_squared

      va = subtract(a[1], a[0])
      vb = subtract(b[1], b[0])
      max_speed_squared = [dot(va, va), dot(vb, vb)].max
      midpoint_bound = radius + Math.sqrt(max_speed_squared) / 2
      return if max_speed_squared.zero? || distance_squared(at(a[0], va, 0.5), at(b[0], vb, 0.5)) > midpoint_bound**2

      endpoint_time = [circle(a, radius), circle(b, radius)].compact.min
      return endpoint_time if a == b

      # В системе отсчёта атакующей головы решаем |A × (B−A)|² = r² |B−A|².
      # Корни учитывают касания внутри движущегося отрезка. Концы проверены отдельно.
      edge = subtract(b[0], a[0])
      edge_velocity = subtract(vb, va)
      c0 = cross(a[0], edge)
      c1 = cross(va, edge) + cross(a[0], edge_velocity)
      c2 = cross(va, edge_velocity)
      polynomial = [c0**2 - radius_squared * dot(edge, edge),
        2 * (c0 * c1 - radius_squared * dot(edge, edge_velocity)),
        c1**2 + 2 * c0 * c2 - radius_squared * dot(edge_velocity, edge_velocity),
        2 * c1 * c2, c2**2]

      roots(polynomial, endpoint_time || 1.0).find do |time|
        point = at(a[0], va, time)
        axis = at(edge, edge_velocity, time)
        projection = -dot(point, axis)
        projection > 0 && projection < dot(axis, axis) &&
          distance_squared(point, at(b[0], vb, time)) <= radius_squared + 1e-8
      end || endpoint_time
    end

    def roots(coefficients, limit)
      coefficients.pop while coefficients.size > 1 && coefficients.last.zero?
      return [] if coefficients.size == 1
      if coefficients.size == 2
        root = -coefficients[0].fdiv(coefficients[1])
        return root.between?(0, limit) ? [root] : []
      end

      # Между корнями производной многочлен монотонен. Отдельно проверяем
      # точки экстремума, поскольку при касании знак может не измениться.
      derivative = coefficients.drop(1).each_with_index.map { |value, index| value * (index + 1) }
      bounds = [0.0, *roots(derivative, limit), limit]
      tolerance = coefficients.sum(&:abs) * ROOT_EPSILON
      previous_value = nil
      found = []
      bounds.each_with_index do |time, index|
        value = evaluate(coefficients, time)
        if previous_value && previous_value * value < 0
          found << bisect(coefficients, bounds[index - 1], time, previous_value)
        end
        found << time if value.abs <= tolerance
        previous_value = value
      end
      found
    end

    def bisect(coefficients, left, right, left_value)
      42.times do
        mid = (left + right) * 0.5
        value = evaluate(coefficients, mid)
        return mid if value.zero?

        if value * left_value > 0
          left = mid
        else
          right = mid
        end
      end
      (left + right) * 0.5
    end

    def evaluate(coefficients, time)
      coefficients.reverse_each.reduce(0.0) { |result, coefficient| result * time + coefficient }
    end

    def distance_squared(a, b)
      edge = subtract(b, a)
      squared = dot(edge, edge)
      return dot(a, a) if squared.zero?

      point = at(a, edge, (-dot(a, edge).fdiv(squared)).clamp(0, 1))
      dot(point, point)
    end

    def at((x, y), (vx, vy), time)
      [x + vx * time, y + vy * time]
    end

    def subtract((ax, ay), (bx, by))
      [ax - bx, ay - by]
    end

    def dot((ax, ay), (bx, by))
      ax * bx + ay * by
    end

    def cross((ax, ay), (bx, by))
      ax * by - ay * bx
    end
  end
end
