# frozen_string_literal: true

source 'https://rubygems.org'

gemspec

group :development, :test do
  gem 'rake'
  gem 'rexml' # to read XML output in specs
  gem 'rspec', '~> 3.13'
  gem 'rubocop', '~> 1.80'
  gem 'rubocop-rake', '~> 0.7'
  # for contract tests only (topolint does not depend on netomox at runtime)
  gem 'netomox', path: ENV.fetch('NETOMOX_PATH', '../netomox')
end
