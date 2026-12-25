class GenerateWrappedScreenshotJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: "generate_wrapped_screenshot", duration: 5.minutes

  def perform(record)
    case record
    when Organization
      Organization::WrappedScreenshotGenerator.generate_all(record)
    when User
      User::WrappedScreenshotGenerator.generate_all(record)
    else
      raise ArgumentError, "Unsupported Wrapped screenshot subject: #{record.class}"
    end
  end
end
