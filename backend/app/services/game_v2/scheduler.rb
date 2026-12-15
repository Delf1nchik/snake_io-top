require_relative "config"

module GameV2
  class Scheduler
    STEP_NS = (Config::STEP_SECONDS * 1_000_000_000).round

    attr_reader :duration_ns, :lateness_ns, :skipped_steps

    def initialize(clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond) }, wait: nil)
      @clock = clock
      @wait = wait || method(:sleep_until)
      @mutex = Mutex.new
      @wakeup = ConditionVariable.new
      @stopped = false
      @duration_ns = 0
      @lateness_ns = 0
      @skipped_steps = 0
    end

    # Блокирующий цикл для одного потока будущего Game Runner.
    # После stop экземпляр завершён. Блок выполняет один фиксированный шаг.
    def run
      deadline = @clock.call + STEP_NS
      until stopped?
        started = @clock.call
        if started < deadline
          @wait.call(deadline)
          next
        end

        # Один плановый шаг и ограниченное число догоняющих шагов.
        (1 + Config::MAX_CATCH_UP_STEPS).times do
          @lateness_ns = started - deadline
          yield
          finished = @clock.call
          @duration_ns = finished - started
          deadline += STEP_NS
          return if stopped?

          started = @clock.call
          break if started < deadline
        end

        # Пока следующий шаг ещё укладывается в свой интервал, оставляем его
        # на следующую итерацию. Иначе даже 1 мс опоздания отбрасывает 50 мс игры.
        next if started < deadline + STEP_NS

        skipped = (started - deadline) / STEP_NS + 1
        @skipped_steps += skipped
        deadline += skipped * STEP_NS
      end
    end

    def stop
      @mutex.synchronize do
        @stopped = true
        @wakeup.broadcast
      end
    end

    private

    def stopped?
      @mutex.synchronize { @stopped }
    end

    def sleep_until(deadline)
      @mutex.synchronize do
        remaining = deadline - @clock.call
        @wakeup.wait(@mutex, remaining / 1_000_000_000.0) if remaining.positive? && !@stopped
      end
    end
  end
end
