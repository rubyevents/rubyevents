# frozen_string_literal: true

namespace :wrapped do
  namespace :cards do
    desc "Regenerate all Wrapped cards (profiles and organizations) by enqueuing jobs"
    task regenerate: :environment do
      enqueue_for_profiles
      enqueue_for_orgs
    end

    desc "Regenerate Wrapped cards for organizations only"
    task org_cards: :environment do
      enqueue_for_orgs
    end

    desc "Regenerate Wrapped cards for profiles only"
    task profile_cards: :environment do
      enqueue_for_profiles
    end
  end
end

def enqueue_for_profiles
  users = User.order(:id)

  failures = []
  total = users.size

  Rails.logger.info("Enqueuing Wrapped card regeneration for #{total} profiles")

  users.each_with_index do |user, index|
    GenerateWrappedScreenshotJob.perform_later(user)
    Rails.logger.info("[#{index + 1}/#{total}] Enqueued profile #{user.slug}")
  rescue => e
    error = "#{e.class}: #{e.message}"
    failures << "profile:#{user.slug}: #{error}"
    Rails.logger.error("[#{index + 1}/#{total}] Failed to enqueue profile #{user.slug}: #{error}")
  end

  if failures.any?
    Rails.logger.error("Failed to enqueue #{failures.size} profile Wrapped card job(s):\n#{failures.join("\n")}")
  else
    Rails.logger.info("Enqueued #{total} profile Wrapped card job(s).")
  end
end

def enqueue_for_orgs
  organizations = Organization.order(:id)

  failures = []
  total = organizations.size

  Rails.logger.info("Enqueuing Wrapped card regeneration for #{total} organizations")

  organizations.each_with_index do |organization, index|
    GenerateWrappedScreenshotJob.perform_later(organization)
    Rails.logger.info("[#{index + 1}/#{total}] Enqueued org #{organization.slug}")
  rescue => e
    error = "#{e.class}: #{e.message}"
    failures << "org:#{organization.slug}: #{error}"
    Rails.logger.error("[#{index + 1}/#{total}] Failed to enqueue org #{organization.slug}: #{error}")
  end

  if failures.any?
    Rails.logger.error("Failed to enqueue #{failures.size} organization Wrapped card job(s):\n#{failures.join("\n")}")
  else
    Rails.logger.info("Enqueued #{total} organization Wrapped card job(s).")
  end
end
