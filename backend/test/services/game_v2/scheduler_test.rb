require "minitest/autorun"
require_relative "../../../app/services/game_v2/scheduler"

module GameV2
  class SchedulerTest < Minitest::Test
    MS = 1_000_000

    def setup
      @now = 0
      @deadlines = []
      @scheduler = Scheduler.new(clock: -> { @now }, wait: method(:advance_to))
    end

    def test_absolute_deadlines_and_execution_time
      starts = []
      @scheduler.run do
        starts << @now
        @now += 7 * MS
        @scheduler.stop if starts.size == 4
      end
      assert_equal [50, 100, 150, 200].map { |ms| ms * MS }, starts
      assert_equal starts, @deadlines
      assert_equal 7 * MS, @scheduler.duration_ns
      assert_equal 0, @scheduler.lateness_ns
    end

    def test_late_wakeup_and_early_wakeup
      starts = []
      delays = [-5, 65, 0]
      wait = ->(deadline) { @now = deadline + delays.shift * MS }
      scheduler = Scheduler.new(clock: -> { @now }, wait: wait)
      scheduler.run do
        starts << [@now / MS, scheduler.lateness_ns / MS]
        scheduler.stop if starts.size == 3
      end
      assert_equal [[115, 65], [115, 15], [150, 0]], starts
      assert_equal 0, scheduler.skipped_steps
    end

    def test_small_overruns_do_not_discard_a_whole_step
      starts = []
      @scheduler.run do
        starts << @now / MS
        @now += (starts.size <= 4 ? 52 : 30) * MS
        @scheduler.stop if starts.size == 6
      end
      assert_equal [50, 102, 154, 206, 258, 300], starts
      assert_equal 0, @scheduler.skipped_steps
    end

    def test_overload_skips_deadlines_without_shifting_the_grid
      starts = []
      @scheduler.run do
        starts << @now / MS
        @now += 523 * MS if starts.one?
        @scheduler.stop if starts.size == 5
      end
      assert_equal [50, 573, 573, 573, 600], starts
      assert_equal 7, @scheduler.skipped_steps
      assert_equal [50 * MS, 600 * MS], @deadlines
    end

    def test_stop_during_catch_up
      count = 0
      @scheduler.run do
        count += 1
        @now += 500 * MS
        @scheduler.stop if count == 2
      end
      assert_equal 2, count
      @scheduler.run { flunk "Цикл уже остановлен" }
    end

    def test_stop_wakes_waiting_thread
      waiting = Queue.new
      reads = 0
      clock = lambda do
        reads += 1
        # Третье чтение происходит под блокировкой перед ожиданием дедлайна.
        waiting << true if reads == 3
        0
      end
      scheduler = Scheduler.new(clock: clock)
      worker = Thread.new { scheduler.run { flunk "Лишний тик" } }
      assert waiting.pop(timeout: 1)
      scheduler.stop
      assert worker.join(1)
      worker.value
    ensure
      worker&.kill
    end

    private

    def advance_to(deadline)
      @deadlines << deadline
      @now = deadline
    end
  end
end
