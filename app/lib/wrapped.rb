class Wrapped
  YEAR = 2026
  START_DATE = Date.new(2026, 12, 13)
  END_DATE = Date.new(2027, 1, 7)

  attr_reader :year

  def self.current
    Wrapped.new(YEAR)
  end

  def self.next
    Wrapped.new(YEAR + 1)
  end

  def self.active?
    Date.current.between?(START_DATE, END_DATE)
  end

  def initialize(year)
    @year = year
  end

  def range
    Date.new(year, 1, 1).all_year
  end
end
