# frozen_string_literal: true

require "open3"

module Yerba
  module Record
    class Changes
      class Repository
        FileChange = Data.define(:before_sha, :after_sha, :status, :before_path, :after_path) do
          def added? = status == "A"
          def removed? = status == "D"
        end

        MISSING_SHA = /\A0+\z/
        FIELD = "\x1f"

        attr_reader :root

        def initialize(root)
          @root = root.to_s
        end

        def resolve(ref)
          raise "Building the changes needs the full git history, run `git fetch --unshallow` first" if git!("rev-parse", "--is-shallow-repository").strip == "true"

          git!("rev-parse", "--verify", "#{ref}^{commit}").strip
        end

        def mainline?(sha, ref)
          git!("rev-list", "--first-parent", ref).each_line(chomp: true).include?(sha)
        end

        def files_at(sha, paths)
          git!("ls-tree", "-r", "--name-only", sha, "--", *paths).lines(chomp: true)
        end

        def files_in(sha, directories)
          git!("ls-tree", sha, "--", *directories.map { |directory| "#{directory}/" }).lines(chomp: true).filter_map do |line|
            details, path = line.split("\t")
            _, type, blob = details.split(" ")

            [path, blob] if type == "blob"
          end
        end

        def each_commit(from:, to:, paths:)
          range = from ? "#{from}..#{to}" : to
          output = git!(
            "-c", "diff.renameLimit=20000", "log", "--first-parent", "-m", "--reverse", "--raw", "--no-abbrev", "-M",
            "--format=#{FIELD}%H#{FIELD}%an#{FIELD}%ct#{FIELD}%s", range, "--", *paths
          )

          commit = nil
          files = []

          output.each_line(chomp: true) do |line|
            if line.start_with?(FIELD)
              yield commit, files if commit

              _, sha, author, time, subject = line.split(FIELD, 5)
              commit = Commit.new(sha: sha, author: author, email: nil, date: Time.zone.at(time.to_i), subject: subject)
              files = []
            elsif line.start_with?(":")
              details, *changed_paths = line.split("\t")
              _, _, before_sha, after_sha, status = details.split(" ")

              files << FileChange.new(before_sha: before_sha, after_sha: after_sha, status: status[0], before_path: changed_paths.first, after_path: changed_paths.last)
            end
          end

          yield commit, files if commit
        end

        def content(sha)
          start_reader unless @input

          @input.puts(sha)
          @input.flush

          _, type, size = @output.gets.split
          raise "Missing git object #{sha}" unless type == "blob"

          content = @output.read(size.to_i)
          @output.read(1)

          content.force_encoding(Encoding::UTF_8)
        end

        def close
          [@input, @output].each { |stream| stream&.close }
          @reader&.value
          @input = @output = @reader = nil
        end

        private

        def start_reader
          @input, @output, @reader = Open3.popen2("git", "cat-file", "--batch", chdir: root)
          @output.binmode
        end

        def git!(*arguments)
          output, error, status = Open3.capture3("git", "-c", "core.quotePath=false", *arguments, chdir: root)
          raise "git #{arguments.first} failed: #{error}" unless status.success?

          output.force_encoding(Encoding::UTF_8).scrub
        end
      end
    end
  end
end
