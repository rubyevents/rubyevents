# Adding Conference Venues to RubyEvents

This guide explains how to add venue information for conferences and events in the RubyEvents platform.

## Overview

Venue data is stored in YAML files within the conference/event directories.
Each conference can have its own venue file that describes the event venue, hotel information, and any secondary locations.

## File Structure

Venues are stored in YAML files at:

```
data/{series-name}/{event-name}/venue.yml
```

For example:

- [`data/sfruby/sfruby-2025/venue.yml`](https://github.com/rubyevents/rubyevents/blob/main/data/sfruby/sfruby-2025/venue.yml)
- [`data/railsconf/railsconf-2025/venue.yml`](https://github.com/rubyevents/rubyevents/blob/main/data/railsconf/railsconf-2025/venue.yml)
- [`data/xoruby/xoruby-atlanta-2025/venue.yml`](https://github.com/rubyevents/rubyevents/blob/main/data/xoruby/xoruby-atlanta-2025/venue.yml)

All permitted fields are defined in [`Static::Venue`.](/app/models/static/venue.rb)

## Generation

Generate a venue.yml using the [VenueGenerator](/lib/generators/venue/venue_generator.rb)!

```bash
bin/rails g venue --event-series=tiny-ruby-conf --event=tiny-ruby-conf-2026 --name="Korjaamo Kino cinema" --address "Töölönkatu 51 A-B, 00250 Helsinki"
```

> [!IMPORTANT]
> The generator uses Geolocator to geocode the address, and fetch coordinates.
> For more accurate results, set your GEOLOCATE_API_KEY in [.env](/.env) to a google api key.
> Otherwise nominatim and open street map will be used for geolocation.

There are multiple optional sections in the venue information, including rooms, spaces, accessibility, and nearby.

To include or exclude these sections, pass flags to the generator.

This includes all sections:

```bash
bin/rails g venue --event-series=tiny-ruby-conf --event=tiny-ruby-conf-2026 --name="Korjaamo Kino cinema" --address "Töölönkatu 51 A-B, 00250 Helsinki" --accessibility --nearby --rooms --spaces
```

This includes only primary venue information:

```bash
bin/rails g venue --event-series=tiny-ruby-conf --event=tiny-ruby-conf-2026 --name="Korjaamo Kino cinema" --address "Töölönkatu 51 A-B, 00250 Helsinki" --no-accessibility --no-nearby --no-rooms --no-spaces
```

Running the generator again for an existing venue updates its primary fields and leaves its additional locations intact.

Check the usage instructions using `--help`.

```bash
bin/rails g venue --help
```

### Adding an additional location

Use `--additional_location` to append a location — such as a hotel or an
afterparty — to an **existing** `venue.yml`. Its value is the location's `kind`,
and the other fields are reused from the regular flags:

```bash
bin/rails g venue --event-series=tiny-ruby-conf --event=tiny-ruby-conf-2026 \
  --additional_location="Afterparty Location" \
  --name="Café & Bar Odessa" \
  --address="Traverssikuja 3, 00510 Helsinki, Finland" \
  --description="Official afterparty venue" \
  --url="https://odessa.example.com"
```

The address is geocoded, map links are generated, and a new entry is appended to
the `locations:` array. The primary venue and the event's coordinates are left
untouched, so you can run the generator once per additional location.

Include "Hotel" in the kind (e.g. `Conference Hotel`) to have the location shown
as a hotel instead of a general "Other Location".

## Step-by-Step Guide

### 1. Check for Existing Venue File

First, check if a venue file already exists:

```bash
ls data/{series-name}/{event}/venue.yml
```

### 2. Create or Edit the Venue File

If the file doesn't exist, create it:

```bash
bin/rails g venue --event-series=tiny-ruby-conf --event=tiny-ruby-conf-2026 --name="Korjaamo Kino cinema" --address "Töölönkatu 51 A-B, 00250 Helsinki"
```

### 3. Gather Venue Information

Collect:

- Event venue information
- Event hotel information
- Any additional locations information

### 4. Structure the YAML

Fill in the template with all relevant information, delete any extraneous fields.

### 5. Add Optional Location Details

#### Accessibility information

```yaml
accessibility:
  wheelchair:
  elevators:
  accessible_restrooms:
  notes:
```

#### Nearby location details from the event organizers

```yaml
nearby:
  public_transport:
  parking:
```

#### Meeting rooms in the venue

```yaml
rooms:
  - name:
    floor:
    capacity:
    instructions:
```

#### Spaces in the venue

```yaml
spaces:
  - name:
    floor:
    instructions:
```

#### Additional Locations

This is an array of additional event locations such as afterparties or secondary venues.

```yaml
locations:
  - name:
    kind:
    description:
    address:
    distance:
    url:
    coordinates:
      latitude:
      longitude:
    maps:
      google:
      apple:
      openstreetmap:
```

Map links are optional, but a venue or location with one of them needs all three. If you only have some, `bin/rails validate:fix` adds the missing ones from the coordinates. Changing the coordinates through the venue generator or `Static::Venue` updates all three.

Links that contain coordinates have to be within 500 m of the venue's `coordinates`. Short Google links (`maps.app.goo.gl`) need network access to check, run `bin/rails validate:short_map_links` for those.

### 6. Format your yaml

Run the linter to automatically format and verify all required properties are present.

```bash
bin/rails validate:all
```

### 5. Run seeds to load data

Run the event series seed to load data.

```bash
bundle exec rake db:seed:event_series[event-series-slug]
```

### 6. Review on your dev server

Start the dev server and review the event.

```bash
bin/dev
```

> [!IMPORTANT]
> Verify the address is correct in the venue map, and all links go to the correct venue.

## Finding Schedule Information

### Official Sources

1. **Conference website**: Look for "Venue" or "About" pages
2. **Event platforms**: Check Sessionize, Eventbrite, or Luma event pages
3. **Mobile apps**: Conference-specific mobile applications
4. **Social media**: Official conference accounts may post venue

### Third-party Sources

- Attendee blog posts with venue information
- Video recordings showing venue information
- Conference programs (PDF downloads)
- Archive sites (Wayback Machine) for past events

## Troubleshooting

### Common Issues

- **Invalid YAML syntax**: Check indentation (use spaces, not tabs)
- **Missing required fields**: Ensure all required properties are present
- **Stringify postal_code**: postal_code must be a string
- **No newlines in address**: Ensure there are no newlines in the address

## Submission Process

1. Fork the RubyEvents repository
2. Setup your dev environment following the steps in [CONTRIBUTING](/CONTRIBUTING.md)
3. Create your venue file in the appropriate directory
4. Run `bin/rails validate:all`
5. Run `bin/rails db:seed` (or `bin/rails db:seed:all` if the event happened more than 6 months ago)
6. Run `bin/dev` and review the event on your dev server
7. Submit a pull request

## Need Help?

If you have questions about contributing venues:

- Open an issue on GitHub
- Check existing venue files for examples
- Reference this documentation

Your contributions help make RubyEvents a comprehensive resource for the Ruby community!
