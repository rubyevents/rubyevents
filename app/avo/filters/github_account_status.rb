class Avo::Filters::GitHubAccountStatus < Avo::Filters::BooleanFilter
  self.name = "GitHub Account Status"

  def apply(request, query, values)
    statuses = values.select { |_status, selected| selected }.keys
    return query if statuses.empty?

    query.where(github_account_status: statuses)
  end

  def options
    {
      mismatch: "Handle belongs to a different account",
      renamed: "Account was renamed",
      missing: "Handle doesn't exist",
      unverified: "No GitHub ID to compare",
      active: "Active"
    }
  end
end
