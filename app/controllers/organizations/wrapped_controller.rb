class Organizations::WrappedController < ApplicationController
  skip_before_action :authenticate_user!

  before_action :set_organization

  def index
    @share_url = organization_wrapped_index_url(organization_slug: @organization.slug)
    @wrapped_data = Organization::WrappedData.new(@organization)

    @year = @wrapped_data.year
    @sponsored_events = @wrapped_data.sponsored_events
    @total_events_sponsored = @wrapped_data.total_events_sponsored
    @talks_at_sponsored_events = @wrapped_data.talks_at_sponsored_events
    @speakers_at_sponsored_events = @wrapped_data.speakers_at_sponsored_events
    @countries_sponsored = @wrapped_data.countries_sponsored
    @sponsor_tiers = @wrapped_data.sponsor_tiers
    @involved_events = @wrapped_data.involved_events
    @involvements = @wrapped_data.involvements
    @involvements_by_role = @wrapped_data.involvements_by_role
    @years_supporting = @wrapped_data.years_supporting

    set_wrapped_meta_tags
  end

  def og_image
    ensure_card_generated

    if @organization.wrapped_card_horizontal.attached?
      disposition = params[:download].present? ? "attachment" : "inline"
      redirect_to rails_blob_url(@organization.wrapped_card_horizontal, disposition: disposition), allow_other_host: true
    else
      head :internal_server_error
    end
  end

  private

  def set_organization
    @organization = Organization.find_by!(slug: params[:organization_slug])
  end

  def set_wrapped_meta_tags
    description = "See #{@organization.name}'s #{@year} Ruby Events Wrapped!"
    title = "#{@organization.name}'s #{@year} Wrapped - RubyEvents.org"
    image_url = og_image_organization_wrapped_index_url(organization_slug: @organization.slug)

    set_meta_tags(
      title: title,
      description: description,
      og: {
        title: title,
        description: description,
        image: image_url,
        type: "website",
        url: @share_url
      },
      twitter: {
        title: title,
        description: description,
        image: image_url,
        card: "summary_large_image"
      }
    )
  end

  def ensure_card_generated
    return if @organization.wrapped_card_current?

    Organization::WrappedScreenshotGenerator.generate_all(@organization)
    @organization.reload
  end
end
