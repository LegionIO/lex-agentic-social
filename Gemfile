# frozen_string_literal: true

source 'https://rubygems.org'

gemspec

gem 'rubocop-legion'

# PR checks stage the exact Data revision that provides local model binding.
data_path = File.expand_path('.ci-dependencies/legion-data', __dir__)
gem 'legion-data', path: data_path if File.directory?(data_path)
