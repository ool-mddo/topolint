# frozen_string_literal: true

require_relative 'lib/topolint/version'

Gem::Specification.new do |spec|
  spec.name = 'topolint'
  spec.version = Topolint::VERSION
  spec.authors = ['corestate55']
  spec.summary = 'YANG schema checker for ool-mddo topology data'
  spec.homepage = 'https://github.com/ool-mddo/topolint'
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 3.4'

  spec.files = Dir['lib/**/*.rb', 'exe/*', 'yang/*.yang', 'README.md', 'LICENSE']
  spec.bindir = 'exe'
  spec.executables = ['topolint']
  spec.add_dependency 'json', '>= 2.13'
  # NOTE: yanglint (libyang3-tools) is required at runtime
  # publish only to GitHub Packages
  spec.metadata['allowed_push_host'] = 'https://rubygems.pkg.github.com/ool-mddo'
  spec.metadata['github_repo'] = 'ssh://github.com/ool-mddo/topolint'
  spec.metadata['rubygems_mfa_required'] = 'true'
end
