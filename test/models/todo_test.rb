require "test_helper"

class TodoTest < ActiveSupport::TestCase
  setup do
    @path = Dir.mktmpdir
    FileUtils.mkdir_p(File.join(@path, "rubyconf/2025"))
    File.write(File.join(@path, "rubyconf/2025/videos.yml"), "---\n# TODO: Add talks\n")
  end

  teardown do
    FileUtils.remove_entry(@path)
  end

  test "file is relative to the searched path" do
    todo = Todo.for_path(@path).sole

    assert_equal "rubyconf/2025/videos.yml", todo.file
    assert_equal 2, todo.line
    assert_equal "Add talks", todo.normalized_content
    assert_equal "rubyconf", todo.series_slug
    assert_equal "2025", todo.event_slug
  end

  test "file starts with the prefix" do
    todo = Todo.for_path(File.join(@path, "rubyconf"), prefix: "rubyconf").sole

    assert_equal "rubyconf/2025/videos.yml", todo.file
    assert_match %r{/data/rubyconf/2025/videos\.yml#L2\z}, todo.github_url
  end
end
