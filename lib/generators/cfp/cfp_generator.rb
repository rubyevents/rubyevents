# frozen_string_literal: true

require "generators/event_base"

class CfpGenerator < Generators::EventBase
  source_root File.expand_path("templates", __dir__)
  TOOL_DESC = "Create or update a new cfp entry in the cfp.yml file of a given event."

  class_option :name, type: :string, desc: "CFP name", group: "Fields"
  class_option :link, type: :string, desc: "CFP link", group: "Fields"
  class_option :open_date, type: :string, desc: "CFP open date (YYYY-MM-DD)", group: "Fields"
  class_option :close_date, type: :string, desc: "CFP close date (YYYY-MM-DD)", group: "Fields"
  class_option :open_time, type: :string, desc: "CFP open time on open_date (HH:MM)", group: "Fields"
  class_option :close_time, type: :string, desc: "CFP close time on close_date (HH:MM)", group: "Fields"
  class_option :timezone, type: :string, desc: "IANA time zone of open_time and close_time (default: the event's timezone)", group: "Fields"

  series_level_files!

  CFP = Struct.new("CFP", :name, :link, :open_date, :open_time, :close_date, :close_time, :timezone)

  def cfp_file
    @cfp_file = File.join([target_directory, "cfp.yml"])
  end

  def ensure_cfp_file_exists
    template "header.yml.tt", @cfp_file unless File.exist?(@cfp_file)
  end

  def find_and_delete_existing_cfp
    cfps = Static::CFP.in_file(@cfp_file)
    existing = cfps.select { |cfp| cfp["name"] == options[:name] || cfp["link"] == options[:link] }

    existing.each do |cfp|
      say "CFP with name '#{cfp["name"]}' and link '#{cfp["link"]}' already exists in #{@cfp_file}. Modifying existing CFP.", :yellow
    end

    @existing_cfp = existing.last&.attributes
    existing.reverse_each { |cfp| cfps.destroy(cfp) }
  end

  def create_cfp_record
    @cfp = CFP.new(
      name: options[:name] || @existing_cfp&.dig("name") || "Call for Proposals",
      link: options[:link] || @existing_cfp&.dig("link") || "",
      open_date: options[:open_date] || @existing_cfp&.dig("open_date") || Date.today.iso8601,
      open_time: options[:open_time] || @existing_cfp&.dig("open_time"),
      close_date: options[:close_date] || @existing_cfp&.dig("close_date") || static_event&.start_date,
      close_time: options[:close_time] || @existing_cfp&.dig("close_time"),
      timezone: options[:timezone] || @existing_cfp&.dig("timezone")
    )
    gsub_file @cfp_file, /\[\]/, ""
    append_to_file cfp_file, template_content("cfp.yml.tt")
  end
end
