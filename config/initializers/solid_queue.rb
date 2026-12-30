# TODO: remove when Solid Queue includes https://github.com/rails/solid_queue/pull/747
ActiveJob::QueueAdapters::SolidQueueAdapter.class_eval do
  def stopping?(_job = nil)
    self.class.stopping
  end
end
