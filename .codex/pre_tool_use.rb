# frozen_string_literal: true

require "json"

REPO_ROOT = File.expand_path("..", __dir__)
PATCH_PATH = /^\*\*\* (?:Add File|Update File|Delete File|Move to): (.+)$/
YAML_CALL = /\bYAML\.(?:load_file|load|parse|safe_load|dump)\b|\.to_yaml\b/
GH_DISCUSSION_WRITE = /(?<![\w.-])gh[ \t]+(?:issue[ \t]+(?:create|comment)|pr[ \t]+(?:comment|review))\b/
GH_API = /(?<![\w.-])gh[ \t]+api\b[^\n;&|]*/
GH_API_WRITE_OPTION = /\s["']?(?:-[XfF]\S*|--(?:method|raw-field|field|input)(?=[='"\s]|$))/

def patch_rejection(patch, cwd)
  patch.scan(PATCH_PATH).each do |(path)|
    target = File.expand_path(path.strip, cwd)
    if target.start_with?("#{REPO_ROOT}/data/")
      return "Use Yerba commands or the Yerba Ruby API to edit files under data/."
    end
    if target.start_with?("#{REPO_ROOT}/lib/schemas/")
      return "Edit the schema block in app/models/static/ (or the shared schema in app/schemas/) and run bin/rails schema:export to regenerate lib/schemas/."
    end
  end
  nil
end

def shell_rejection(command)
  command = command.gsub(/\\\r?\n/, "")
  if command.match?(YAML_CALL)
    return "Use Yerba.parse_file to read YAML, doc.save! to write changes, or Yerba::Document.from(object) to build a YAML document."
  end
  if command.match?(GH_DISCUSSION_WRITE) || command.scan(GH_API).any? { |call| call.match?(GH_API_WRITE_OPTION) }
    return "This repository blocks GitHub issue creation, issue and PR comments, PR reviews, and gh api calls with method or payload options."
  end
  nil
end

input = JSON.parse($stdin.read)
command = input.fetch("tool_input").fetch("command")
reason = case input.fetch("tool_name")
when "apply_patch"
  patch_rejection(command, input.fetch("cwd"))
when "Bash"
  shell_rejection(command)
end

if reason
  puts JSON.generate(
    hookSpecificOutput: {
      hookEventName: "PreToolUse",
      permissionDecision: "deny",
      permissionDecisionReason: reason
    }
  )
end
