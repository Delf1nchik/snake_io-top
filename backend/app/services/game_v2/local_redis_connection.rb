require "redis_client/ruby_connection"
require "timeout"

module GameV2
  # В Windows ожидание wait_readable после write_nonblock добавляет 10–25 мс
  # даже к локальному PING. Оставляем RESP, авторизацию и буфер redis-client,
  # заменяем только ввод-вывод выделенного локального TCP-соединения GameV2.
  class LocalRedisConnection < RedisClient::RubyConnection
    class LocalIO
      def initialize(socket)
        @socket = socket
      end

      def to_io = @socket

      def read_nonblock(size, buffer, exception:)
        @socket.readpartial(size, buffer)
      end

      def write_nonblock(data, exception:)
        @socket.write(data)
      end
    end

    # IO#timeout на Windows не прерывает readpartial при пропаже сервера.
    def read(timeout = nil)
      Timeout.timeout(timeout || @read_timeout, RedisClient::ReadTimeoutError) { super }
    end

    def write(command)
      Timeout.timeout(@write_timeout, RedisClient::WriteTimeoutError) { super }
    end

    def write_multi(commands)
      Timeout.timeout(@write_timeout, RedisClient::WriteTimeoutError) { super }
    end

    private

    def connect
      @server_key = @config.server_key
      socket = TCPSocket.new(@config.host, @config.port, connect_timeout: @connect_timeout)
      socket.setsockopt(Socket::IPPROTO_TCP, Socket::TCP_NODELAY, 1)
      enable_socket_keep_alive(socket)
      @io = BufferedIO.new(LocalIO.new(socket), read_timeout: @read_timeout, write_timeout: @write_timeout)
      true
    rescue SystemCallError, IOError, SocketError => e
      socket&.close
      raise RedisClient::CannotConnectError, e.message
    end
  end
end
