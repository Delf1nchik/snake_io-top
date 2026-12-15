module GameV2
  class ResultsWorker
    def initialize(store: RedisStore.new)
      @store = store
    end

    def drain(stopping: -> { false })
      @store.each_pending_result do |id, owner, result|
        break if stopping.call

        begin
          Rails.application.executor.wrap { RecordMatchJob.perform_now(owner, result) }
          # Подтверждаем только после завершения транзакции. При сбое повтор
          # безопасен благодаря уникальному game_uid и блокировке пользователя.
          @store.acknowledge_result(id)
        rescue StandardError => error
          Rails.logger.error("GameV2: итог #{id} остаётся в очереди (#{error.class})")
        end
      end
    end
  end
end
