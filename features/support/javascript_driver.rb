# Scenarios tagged @javascript run in headless Chrome, so the Stimulus controllers really execute.
# Everything else stays on rack_test and needs no browser.
Capybara.register_driver :headless_chrome do |app|
  options = Selenium::WebDriver::Chrome::Options.new
  %w[headless=new autoplay-policy=no-user-gesture-required mute-audio window-size=430,932 use-fake-device-for-media-stream use-fake-ui-for-media-stream].each do |argument|
    options.add_argument("--#{argument}")
  end
  Capybara::Selenium::Driver.new(app, browser: :chrome, options:)
end

Capybara.javascript_driver = :headless_chrome
Capybara.default_max_wait_time = 5

# Capybara 3.40 clears the browser between scenarios with Storage.clearDataForOrigin and origin "*".
# Chrome 158 refuses that ("* is not a valid URL"), which fails every @javascript scenario at reset.
# Clear the cookies outright and the remaining storage for the test server's own origin instead.
module ChromeStorageReset
  private

  def execute_cdp(command, params = {})
    return super unless command == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")
    origin = Capybara.app_host || Capybara.current_session.server&.base_url
    super(command, params.merge(origin:)) if origin
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeStorageReset)
