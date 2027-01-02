# frozen_string_literal: true

require 'optparse'
require 'topolint'

module Topolint
  # Command line interface
  # exit status: 0 = valid, 1 = invalid data, 2 = cannot check
  class CLI
    BANNER = 'Usage: topolint [options] FILE... (only one FILE with --to-xml)'

    def initialize(out: $stdout, err: $stderr)
      @out = out
      @err = err
      @options = { networks: [], modules: [], format: 'text', to_xml: false }
    end

    # @return [Integer] exit status
    def run(argv)
      files = parser.parse(argv)
      return usage if files.empty?

      @options[:to_xml] ? convert(files) : check(files)
    rescue OptionParser::ParseError, ExecutionError => e
      error(e.message)
    end

    private

    def parser
      OptionParser.new(BANNER) do |o|
        o.on('-n', '--network NAME', 'check only this network (repeatable)') { |v| @options[:networks] << v }
        o.on('-y', '--yang FILE', 'additional YANG module (repeatable)') { |v| add_module(v) }
        o.on('-f', '--format FORMAT', %w[text json], 'text (default) or json') { |v| @options[:format] = v }
        o.on('-x', '--to-xml', 'convert a valid file into XML') { @options[:to_xml] = true }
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

    # write only XML into the standard output, to be redirected into a file
    def convert(files)
      # XML documents cannot be concatenated
      return error('--to-xml takes only one file') unless files.length == 1

      file = files.first
      result = Validator.new(extra_modules: @options[:modules]).to_xml(read(file), networks: @options[:networks])
      return print_xml(result.output) if result.valid?

      print_results({ file => result }, @err)
      1
    rescue ArgumentError, SystemCallError, JSON::JSONError, EncodingError => e
      error("#{files.first}: #{e.message}")
    end

    def print_xml(text)
      @out.write(text)
      0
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

    def print_results(results, io = @out)
      return io.puts(JSON.pretty_generate(results.transform_values(&:to_h))) if @options[:format] == 'json'

      results.each do |file, result|
        io.puts "#{file}: #{result.valid? ? 'OK' : "#{result.messages.length} error(s)"}"
        result.messages.each { |m| io.puts "  [#{m.severity}] #{m.path}: #{m.message}" }
      end
    end
  end
end
