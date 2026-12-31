# frozen_string_literal: true

# duplicated keys can be rejected since json 2.13 (the default gem of Ruby 3.4 ignores them)
gem 'json', '>= 2.13'
require 'json'
require 'topolint/version'
require 'topolint/result'
require 'topolint/preprocessor'
require 'topolint/validator'
