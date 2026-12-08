ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "minitest/mock"

ActiveRecord::Migration.maintain_test_schema!
ActiveJob::Base.queue_adapter = :test

module TestUsers
  def create_user(overrides = {})
    User.create!(
      {
        email: "player@example.test",
        nickname: "Player_1",
        password: "secret123",
        password_confirmation: "secret123"
      }.merge(overrides)
    )
  end

  def auth_headers_for(user)
    { "Authorization" => "Bearer #{JsonWebToken.encode(user)}" }
  end
end

class ActiveSupport::TestCase
  include TestUsers

  parallelize(workers: 1)
end

class ActionDispatch::IntegrationTest
  include TestUsers
end
