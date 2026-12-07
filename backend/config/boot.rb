# На Windows libpq.dll лежит рядом с сервером PostgreSQL и не в PATH.
pg_bin = "C:/Program Files/PostgreSQL/17/bin"
if File.directory?(pg_bin) && !(ENV["PATH"] || "").include?(pg_bin)
  ENV["PATH"] = "#{pg_bin};#{ENV['PATH']}"
end

ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)

require "bundler/setup" # Set up gems listed in the Gemfile.
require "bootsnap/setup" # Speed up boot time by caching expensive operations.
