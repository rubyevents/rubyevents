require "test_helper"

class WrappedTest < ActiveSupport::TestCase
  test "current uses the canonical year" do
    assert_equal Wrapped::YEAR, Wrapped.current.year
  end

  test "next is the year after the canonical year" do
    assert_equal Wrapped::YEAR + 1, Wrapped.next.year
  end

  test "range covers the whole year" do
    assert_equal Date.new(Wrapped::YEAR, 1, 1), Wrapped.current.range.begin
    assert_equal Date.new(Wrapped::YEAR, 12, 31), Wrapped.current.range.end
  end
end
