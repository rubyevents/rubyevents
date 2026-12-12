# frozen_string_literal: true

require "test_helper"

class Static::Validators::YerbaCommandTest < ActiveSupport::TestCase
  PATH = Rails.root.join("data/testconf/testconf-2024/videos.yml").to_s

  test "set uses a path relative to the project and runs yerba apply afterwards" do
    assert_equal %(bundle exec yerba set data/testconf/testconf-2024/videos.yml "[0].kind" "keynote" && bundle exec yerba apply data/testconf/testconf-2024/videos.yml),
      Static::Validators::YerbaCommand.set(PATH, "[0].kind", "keynote")
  end

  test "set adds --if-missing for a key that isn't there yet" do
    assert_includes Static::Validators::YerbaCommand.set(PATH, "[0].language", "English", if_missing: true), %("[0].language" "English" --if-missing &&)
  end

  test "quotes values for the shell" do
    assert_includes Static::Validators::YerbaCommand.set(PATH, "[0].title", %(Say "hi" for $5 `now` \\o/)), %("Say \\"hi\\" for \\$5 \\`now\\` \\\\o/")
  end

  test "remove removes the value, or deletes the key for the last one" do
    assert_equal %(bundle exec yerba remove data/testconf/testconf-2024/videos.yml "removed_talk_ids" "talk-1" && bundle exec yerba apply data/testconf/testconf-2024/videos.yml),
      Static::Validators::YerbaCommand.remove(PATH, "removed_talk_ids", "talk-1", count: 2)
    assert_equal %(bundle exec yerba delete data/testconf/testconf-2024/videos.yml "removed_talk_ids" && bundle exec yerba apply data/testconf/testconf-2024/videos.yml),
      Static::Validators::YerbaCommand.remove(PATH, "removed_talk_ids", "talk-1", count: 1)
  end

  test "delete_item deletes the item, or the whole sequence for the last one" do
    assert_includes Static::Validators::YerbaCommand.delete_item(PATH, "[3].aliases", 1, count: 2), %(yerba delete data/testconf/testconf-2024/videos.yml "[3].aliases[1]" &&)
    assert_includes Static::Validators::YerbaCommand.delete_item(PATH, "[3].aliases", 0, count: 1), %(yerba delete data/testconf/testconf-2024/videos.yml "[3].aliases" &&)
  end

  test "selector joins the record's selector and the key" do
    talk = Struct.new(:selector).new("[2].talks[1]")
    event = Struct.new(:selector).new(nil)

    assert_equal "[2].talks[1].kind", Static::Validators::YerbaCommand.selector(talk, "kind")
    assert_equal "id", Static::Validators::YerbaCommand.selector(event, "id")
  end
end
