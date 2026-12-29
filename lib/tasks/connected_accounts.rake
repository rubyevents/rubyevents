namespace :connected_accounts do
  desc "Backfill missing GitHub uids using each account's own OAuth token"
  task backfill_github_uids: :environment do
    results = Hash.new(0)

    ConnectedAccount.github.where(uid: [nil, ""]).find_each do |account|
      results[account.backfill_github_uid] += 1
    end

    puts "GitHub uid backfill: #{results.presence || "nothing to do"}"
  end

  desc "Backfill missing GitHub uids from the saved GitHub profile for users without an email"
  task backfill_github_uids_from_profiles: :environment do
    results = Hash.new(0)

    ConnectedAccount.github.where(uid: [nil, ""]).includes(:user).find_each do |account|
      results[account.backfill_github_uid_from_profile] += 1
    end

    puts "GitHub uid backfill from profiles: #{results.presence || "nothing to do"}"
  end
end
