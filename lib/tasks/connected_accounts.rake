namespace :connected_accounts do
  desc "Backfill missing GitHub uids using each account's own OAuth token"
  task backfill_github_uids: :environment do
    results = Hash.new(0)

    ConnectedAccount.github.where(uid: [nil, ""]).find_each do |account|
      results[account.backfill_github_uid] += 1
    end

    puts "GitHub uid backfill: #{results.presence || "nothing to do"}"
  end
end
