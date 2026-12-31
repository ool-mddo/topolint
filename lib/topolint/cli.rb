# frozen_string_literal: true

require 'optparse'
require 'topolint'

module Topolint
  # Command line interface
  # exit status: 0 = valid, 1 = invalid data, 2 = cannot check
  class CLI
    BANNER = 'Usage: topolint [options] FILE...'

    def initialize(out: $stdout, err: $stderr)
      @out = out
      @err = err
      @options = { networks: [], modules: [], format: 'text' }
    end

    # @return [Integer] exit status
    def run(argv)
      files = parser.parse(argv)
      return usage if files.empty?

      check(files)
    rescue OptionParser::ParseError, ExecutionError => e
      error(e.message)
    end

    private

    def parser
      OptionParser.new(BANNER) do |o|
        o.on('-n', '--network NAME', 'check only this network (repeatable)') { |v| @options[:networks] << v }
        o.on('-y', '--yang FILE', 'additional YANG module (repeatable)') { |v| add_module(v) }
        o.on('-f', '--format FORMAT', %w[text json], 'text (default) or json') { |v| @options[:format] = v }
      end
    end

    def add_module(file)
      raise OptionParser::InvalidArgument, "#{file} (not a .yang file)" unless file.end_with?('.yang')

      @options[:modules] << file
    end

    def usage
      @err.puts parser.help
      2
    end

    # a file which cannot be checked does not stop checks of other files
    def check(files)
      validator = Validator.new(extra_modules: @options[:modules])
      failed = false
      results = files.each_with_object({}) do |file, hash|
        hash[file] = validator.validate(read(file), networks: @options[:networks])
      rescue ExecutionError, ArgumentError, SystemCallError, JSON::JSONError, EncodingError => e
        failed = true
        error("#{file}: #{e.message}")
      end
      print_results(results) unless results.empty?
      return 2 if failed

      results.values.all?(&:valid?) ? 0 : 1
    end

    def read(file)
      text = File.read(file, mode: 'rb:BOM|UTF-8')
      raise EncodingError, 'not a UTF-8 text' unless text.valid_encoding?

      JSON.parse(text, allow_duplicate_key: false)
    end

    def error(message)
      @err.puts "topolint: #{message}"
      2
    end

    def print_results(results)
      return @out.puts(JSON.pretty_generate(results.transform_values(&:to_h))) if @options[:format] == 'json'

      results.each do |file, result|
        @out.puts "#{file}: #{result.valid? ? 'OK' : "#{result.messages.length} error(s)"}"
        result.messages.each { |m| @out.puts "  [#{m.severity}] #{m.path}: #{m.message}" }
      end
    end
  end
end
