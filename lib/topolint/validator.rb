# frozen_string_literal: true

require 'json'
require 'open3'
require 'tempfile'

module Topolint
  # yanglint could not run or returned an unknown output
  class ExecutionError < StandardError; end

  # Validate topology data with YANG schema, using yanglint
  class Validator
    YANG_DIR = File.expand_path('../../yang', __dir__)
    MODULES = %w[
      ietf-network@2018-02-26.yang
      ietf-network-topology@2018-02-26.yang
      mddo-topology.yang
    ].freeze
    # a log entry of yanglint may have several lines (e.g. union type errors)
    LOG_HEAD = /^(?=libyang (?:err|warn)|YANGLINT\[)/
    # e.g. `libyang err : Invalid value. (/ietf-network:networks/network) (line 1)`
    # NOTE: a message may contain `(/` (patterns of types) and a list key in the path may too,
    #   so the path is recognized by its head `/module-name:`.
    LOG_ENTRY = %r{\A
      libyang\ (?<severity>err|warn)\s*:\s*
      (?<message>.*?)
      (?:\s*\((?<path>/[\w.-]+:.*?)\))?
      (?:\s*\(line\ \d+\))?\s*\z}mx

    # @param [Array<String>] extra_modules YANG files of user extensions
    # @param [String] yanglint Path of the yanglint command
    def initialize(extra_modules: [], yanglint: ENV.fetch('TOPOLINT_YANGLINT', 'yanglint'))
      @extra_modules = extra_modules.map { |f| File.expand_path(f) }
      @yanglint = yanglint
      reject_shadowing_modules
    end

    # @param [Hash] data Raw topology data (do not pass data normalized by netomox)
    # @param [Array<String>] networks Network names to validate (all networks if empty)
    # @return [Result]
    def validate(data, networks: [])
      # yanglint accepts an empty object, but it is not a topology data
      return top_error unless data.is_a?(Hash) && data[Preprocessor::NETWORKS_KEY].is_a?(Hash)

      data = Preprocessor.select_networks(data, networks) unless networks.empty?
      run(Preprocessor.strip_diff_state(data))
    end

    private

    # yanglint searches the directory of an additional module for imports and submodules,
    # so that a file there could replace a bundled schema without any warning
    def reject_shadowing_modules
      bundled = module_names(YANG_DIR)
      @extra_modules.map { |f| File.dirname(f) }.uniq.each do |dir|
        next if File.identical?(dir, YANG_DIR)

        shadowed = module_names(dir) & bundled
        next if shadowed.empty?

        raise ExecutionError, "#{dir} must not have modules of the bundled names: #{shadowed.join(', ')}"
      end
    end

    def module_names(dir)
      Dir.children(dir).grep(/\.(yang|yin)\z/).map { |f| f.sub(/(@[\d-]+)?\.(yang|yin)\z/, '') }
    rescue SystemCallError => e
      raise ExecutionError, e.message
    end

    def top_error
      message = "Topology data must have `#{Preprocessor::NETWORKS_KEY}` object"
      Result.new([Message.new(severity: 'error', path: '/', message: message)])
    end

    def run(data)
      Tempfile.create(['topolint', '.json'], encoding: Encoding::UTF_8) do |file|
        file.write(JSON.generate(data))
        file.close
        _, stderr, status = Open3.capture3(*command(file.path), binmode: true)
        # do not depend on the locale
        parse(stderr.force_encoding(Encoding::UTF_8).scrub, status)
      end
    rescue SystemCallError => e
      raise ExecutionError, "cannot execute yanglint: #{e.message}"
    rescue JSON::JSONError, EncodingError => e
      raise ExecutionError, "cannot write data as JSON: #{e.message}"
    end

    def command(path)
      search_dirs = [YANG_DIR, *@extra_modules.map { |f| File.dirname(f) }].uniq
      [@yanglint, *search_dirs.flat_map { |d| ['-p', d] }, '-t', 'data',
       *MODULES.map { |m| File.join(YANG_DIR, m) }, *@extra_modules, path]
    end

    def parse(stderr, status)
      return Result.new if status.success?

      messages = stderr.split(LOG_HEAD).filter_map { |entry| to_message(entry) }
      # a failure without data errors (e.g. broken schema) must not be reported as a result of the data
      raise ExecutionError, "yanglint failed: #{stderr}" unless data_error?(stderr, messages)

      Result.new(messages.uniq)
    end

    def data_error?(stderr, messages)
      stderr.include?('Failed to parse input data') && messages.any? { |m| m.severity == 'error' }
    end

    def to_message(entry)
      match = LOG_ENTRY.match(entry)
      return nil unless match

      severity = match[:severity] == 'err' ? 'error' : 'warn'
      Message.new(severity: severity, path: match[:path] || '/', message: match[:message].split.join(' '))
    end
  end
end
