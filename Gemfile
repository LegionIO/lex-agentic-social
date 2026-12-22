# frozen_string_literal: true

source 'https://rubygems.org'

gemspec

# Pull requests use the pinned companion. In the workspace, use the original
# sibling gems when present. Standalone installs use published dependencies.
companions = File.expand_path('.ci-dependencies', __dir__)
%w[legion-data legion-llm legion-mcp extensions-ai/lex-llm].each do |sibling|
  name = File.basename(sibling)
  path = File.directory?(companions) ? File.join(companions, name) : File.expand_path("../../#{sibling}", __dir__)
  gem name, path: path, require: false if File.directory?(path) && File.file?(File.join(path, "#{name}.gemspec"))
end

gem 'rubocop-legion'
