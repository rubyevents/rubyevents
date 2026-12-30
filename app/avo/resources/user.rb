class Avo::Resources::User < Avo::BaseResource
  self.title = -> { [record.name, record.github_handle.presence&.then { |gh| "(@#{gh})" }, "(##{record.id})"].compact.join(" ") }
  self.includes = []

  self.description = -> {
    if view == :index
      orphaned = Avo::Filters::BaseFilter.encode_filters({"Avo::Filters::Orphaned" => {"orphaned" => true}})
      duplicates = Avo::Filters::BaseFilter.encode_filters({"Avo::Filters::DuplicateAlias" => {"duplicate_alias" => true}})
      url_helpers = Avo::Engine.routes.url_helpers

      view_context.safe_join([
        view_context.link_to("Orphaned Users", url_helpers.resources_users_path(encoded_filters: orphaned), class: "btn btn-sm btn-outline btn-error mr-2"),
        view_context.link_to("Duplicate Aliases", url_helpers.resources_users_path(encoded_filters: duplicates), class: "btn btn-sm btn-outline btn-warning")
      ])
    end
  }

  self.find_record_method = -> {
    if id.is_a?(Array)
      if id.first.to_i == 0
        query.where(slug: id).or(query.where(github_handle: id))
      else
        query.where(id: id)
      end
    else
      (id.to_i == 0) ? (query.find_by_slug_or_alias(id) || query.find_by_github_handle(id)) : query.find(id)
    end
  }

  self.search = {
    query: -> { query.where("lower(name) LIKE ? OR email LIKE ? OR lower(github_handle) LIKE ?", "%#{params[:q]&.downcase}%", "%#{params[:q]}%", "%#{params[:q]&.downcase}%") },
    item: -> {
      {
        title: [record.name, record.github_handle.presence&.then { |gh| "(@#{gh})" }].compact.join(" "),
        description: "ID: #{record.id}"
      }
    }
  }

  self.external_link = -> {
    main_app.profile_path(record)
  }

  def fields
    field :id, as: :id, link_to_record: true
    field :name, as: :text, link_to_record: true
    field :email, as: :text, link_to_record: true, format_using: -> { value&.truncate(30) }, only_on: :index
    field :email, as: :text, link_to_record: true, hide_on: :index
    field :github_handle, as: :text, link_to_record: true
    field :github_account_status, as: :text, hide_on: :index, readonly: true
    field :github_account_renamed_to, as: :text, hide_on: :index, readonly: true
    field :github_account_checked_at, as: :date_time, hide_on: :index, readonly: true
    field :admin, as: :boolean
    field :marked_for_deletion, as: :boolean, hide_on: :index
    field :suspicion_marked_at, as: :date_time, hide_on: :index
    field :suspicion_cleared_at, as: :date_time, hide_on: :index

    field :orphaned, name: "Orphaned", as: :boolean, hide_on: [:forms] do
      record.orphaned?
    end

    field :duplicate_alias, name: "Duplicate Alias", as: :boolean, hide_on: [:forms] do
      record.duplicate_alias?
    end

    field :main_speaker, name: "Main Speaker", as: :text, as_html: true, hide_on: [:index, :forms],
      format_using: -> {
        main_user = record.find_main_speaker
        if main_user && main_user.id != record.id
          view_context.link_to(main_user.name, Avo::Engine.routes.url_helpers.resources_user_path(main_user))
        end
      } do
        record.main_speaker_name
      end

    field :slug, as: :text, hide_on: :index
    field :bio, as: :textarea, hide_on: :index
    field :website, as: :text, hide_on: :index
    field :twitter, as: :text, hide_on: :index
    field :bsky, as: :text, hide_on: :index
    field :linkedin, as: :text, hide_on: :index
    field :mastodon, as: :text, hide_on: :index
    field :speakerdeck, as: :text, hide_on: :index
    field :pronouns, as: :text, hide_on: :index
    field :pronouns_type, as: :text, hide_on: :index
    field :location, as: :text, hide_on: :index
    field :city, as: :text, hide_on: :index, readonly: true
    field :state_code, as: :text, hide_on: :index, readonly: true
    field :country_code, as: :text, hide_on: :index, readonly: true
    field :latitude, as: :number, hide_on: :index, readonly: true
    field :longitude, as: :number, hide_on: :index, readonly: true
    field :geocode_metadata, as: :code, hide_on: :index, readonly: true
    field :talks_count, as: :number, sortable: true

    field :aliases, as: :has_many, hide_on: :index
    field :talks, as: :has_many, hide_on: :index
    field :user_talks, as: :has_many, hide_on: :index
    field :connected_accounts, as: :has_many
    field :sessions, as: :has_many
    field :event_participations, as: :has_many, hide_on: :index, use_resource: Avo::Resources::EventParticipation
    field :participated_events, as: :has_many, hide_on: :index, use_resource: Avo::Resources::Event
    field :event_involvements, as: :has_many, hide_on: :index
  end

  def filters
    filter Avo::Filters::Name
    filter Avo::Filters::Slug
    filter Avo::Filters::GitHubHandle
    filter Avo::Filters::GitHubHandlePresence
    filter Avo::Filters::GitHubAccountStatus
    filter Avo::Filters::BioPresence
    filter Avo::Filters::LocationPresence
    filter Avo::Filters::GeocodedPresence
    filter Avo::Filters::Suspicious
    filter Avo::Filters::HasDuplicate
    filter Avo::Filters::Orphaned
    filter Avo::Filters::DuplicateAlias
  end

  def actions
    action Avo::Actions::UserFetchGitHub
    action Avo::Actions::GeocodeRecord
    action Avo::Actions::ClearUser
    action Avo::Actions::AssignCanonicalUser
    action Avo::Actions::MergeDuplicateAlias
  end
end
