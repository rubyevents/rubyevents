namespace :wrapped do
  namespace :org_cards do
    desc "Regenerate Wrapped OG cards for all organizations"
    task regenerate: :environment do
      organizations = Organization.order(:id).to_a
      failures = []

      Rails.logger.info("Enqueuing Wrapped card regeneration for #{organizations.size} organization(s)")

      organizations.each_with_index do |organization, index|
        GenerateWrappedScreenshotJob.perform_later(organization)
        Rails.logger.info("[#{index + 1}/#{organizations.size}] Enqueued #{organization.slug}")
      rescue => e
        error = "#{e.class}: #{e.message}"
        failures << "#{organization.slug}: #{error}"
        Rails.logger.error("[#{index + 1}/#{organizations.size}] Failed to enqueue #{organization.slug}: #{error}")
      end

      if failures.any?
        Rails.logger.error("Failed to enqueue #{failures.size} organization Wrapped card job(s):\n#{failures.join("\n")}")
      else
        Rails.logger.info("Enqueued #{organizations.size} organization Wrapped card job(s).")
      end
    end
  end
end
