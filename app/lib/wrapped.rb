class Wrapped
  YEAR = 2026

  attr_reader :year

  def self.current
    Wrapped.new(YEAR)
  end

  def self.next
    Wrapped.new(YEAR + 1)
  end

  def initialize(year)
    @year = year
  end

  def range
    Date.new(year, 1, 1).all_year
  end
end
