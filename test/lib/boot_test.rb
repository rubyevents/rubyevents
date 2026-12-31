require "test_helper"
require "open3"

class BootTest < ActiveSupport::TestCase
  BOOT_SCRIPT = <<~RUBY
    require "active_support"
    require "active_support/notifications"

    queries = []
    ActiveSupport::Notifications.subscribe("sql.active_record") { |event| queries << event.payload[:sql] }

    require "./config/environment"

    puts "BOOTED", queries
  RUBY

  test "booting doesn't query the database" do
    assert_empty queries_during_boot("CI" => nil)
  end

  test "booting with eager loading doesn't query the database" do
    assert_empty queries_during_boot("CI" => "1")
  end

  private

  def queries_during_boot(env)
    output, errors, status = Open3.capture3(env.merge("RAILS_ENV" => "test"), RbConfig.ruby, "-e", BOOT_SCRIPT, chdir: Rails.root.to_s)

    assert status.success?, errors
    assert_includes output, "BOOTED\n"

    output.split("BOOTED\n", 2).last.lines(chomp: true).compact_blank
  end
end
