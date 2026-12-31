# frozen_string_literal: true

source 'https://rubygems.org'

gemspec

group :development, :test do
  gem 'rake'
  gem 'rspec', '~> 3.13'
  # for contract tests only (topolint does not depend on netomox at runtime)
  gem 'netomox', path: ENV.fetch('NETOMOX_PATH', '../netomox')
end
