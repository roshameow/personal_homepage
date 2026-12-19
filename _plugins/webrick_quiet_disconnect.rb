# frozen_string_literal: true

# `jekyll serve` only: browsers keep idle keep-alive connections open and reset
# them when a tab is closed or reloaded. WEBrick then logs the reset from
# `sock.eof?` as an ERROR with a backtrace, although no request was lost.
# Drop only these client-disconnect errors; every other error is still logged.
begin
  require "webrick"
rescue LoadError
  # WEBrick is not available (it is only needed by `jekyll serve`).
end

if defined?(WEBrick::BasicLog)
  module QuietClientDisconnect
    IGNORED = [Errno::ECONNRESET, Errno::ECONNABORTED, Errno::EPIPE].freeze

    def error(message)
      return if IGNORED.any? { |klass| message.is_a?(klass) }

      super
    end
  end

  WEBrick::BasicLog.prepend(QuietClientDisconnect) unless WEBrick::BasicLog < QuietClientDisconnect
end
