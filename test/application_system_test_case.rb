require "test_helper"

Capybara.register_driver :headless_chrome do |app|
  options = ::Selenium::WebDriver::Chrome::Options.new
  options.add_argument("--headless") unless ActiveModel::Type::Boolean.new.cast(ENV["HEADFUL"])
  options.add_argument("--window-size=1920,1080")

  client = Selenium::WebDriver::Remote::Http::Default.new
  client.read_timeout = 240

  Capybara::Selenium::Driver.new(app, browser: :chrome, capabilities: [options], http_client: client)
end

Capybara.javascript_driver = :headless_chrome

# Capybara 3.40 resets the session with `Storage.clearDataForOrigin` and an
# origin of "*", which Chrome 158 rejects as an invalid URL. Clear cookies
# browser-wide and the rest of the storage for the test server's origin instead.
# Remove once Capybara ships a fix: https://github.com/teamcapybara/capybara/issues/2865
#
module ChromeStorageClearFix
  private

  def execute_cdp(cmd, params = {})
    return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")

    origin = Capybara.current_session.server&.base_url
    super(cmd, params.merge(origin: origin)) if origin
  end
end

patched_capybara_version = Gem::Version.new("3.40.0")
capybara_version = Gem.loaded_specs.fetch("capybara").version

unless capybara_version == patched_capybara_version
  raise <<~MESSAGE
    Capybara is now #{capybara_version}, but ChromeStorageClearFix in #{__FILE__} was written for #{patched_capybara_version}.
    Check whether this release fixes https://github.com/teamcapybara/capybara/issues/2865:
    - If it does, remove ChromeStorageClearFix and this version check.
    - If it doesn't, bump patched_capybara_version to #{capybara_version}.
  MESSAGE
end

Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeStorageClearFix)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [1400, 1400]

  def sign_in_as(user)
    visit new_session_url
    fill_in :email, with: user.email
    fill_in :password, with: "Secret1*3*5*"
    click_on "Sign in"

    assert_current_path root_url
    user
  end

  def wait_for_turbo(timeout = 2)
    if has_css?(".turbo-progress-bar", visible: true, wait: 0.25.seconds)
      has_no_css?(".turbo-progress-bar", wait: timeout)
    end
  end

  def wait_for_turbo_stream_connected(streamable: nil)
    if streamable
      signed_stream_name = Turbo::StreamsChannel.signed_stream_name(streamable)
      assert_selector("turbo-cable-stream-source[connected][channel=\"Turbo::StreamsChannel\"][signed-stream-name=\"#{signed_stream_name}\"]", visible: :all)
    else
      assert_selector("turbo-cable-stream-source[connected][channel=\"Turbo::StreamsChannel\"]", visible: :all)
    end
  end
end

Capybara.default_max_wait_time = 5 # Set the wait time in seconds
