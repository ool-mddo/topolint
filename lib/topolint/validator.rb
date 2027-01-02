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

    DEFAULT_TIMEOUT = 60 # seconds

    # yanglint writes nothing for data without networks, but an empty text is not an XML document
    EMPTY_XML = %(<networks xmlns="urn:ietf:params:xml:ns:yang:ietf-network"/>\n)

    # @param [Array<String>] extra_modules YANG files of user extensions
    # @param [String] yanglint Path of the yanglint command
    # @param [Numeric] timeout Seconds to wait for yanglint
    def initialize(extra_modules: [], yanglint: ENV.fetch('TOPOLINT_YANGLINT', 'yanglint'),
                   timeout: DEFAULT_TIMEOUT)
      @extra_modules = extra_modules.map { |f| File.expand_path(f) }
      @yanglint = yanglint
      @timeout = timeout
      reject_shadowing_modules
    end

    # @param [Hash] data Raw topology data (do not pass data normalized by netomox)
    # @param [Array<String>] networks Network names to validate (all networks if empty)
    # @return [Result]
    def validate(data, networks: [])
      process(data, networks) { |input| run(input) }
    end

    # Validate the data and convert it into XML (RFC 7950 encoding)
    # NOTE: diff state is not included. Lists without `ordered-by user` may be reordered.
    # @param [Hash] data Raw topology data
    # @param [Array<String>] networks Network names to convert (all networks if empty)
    # @return [Result] `output` has the XML text if the data is valid
    def to_xml(data, networks: [])
      process(data, networks) { |input| convert(input, 'xml') }
    end

    private

    def process(data, networks)
      # yanglint accepts an empty object, but it is not a topology data
      return top_error unless data.is_a?(Hash) && data[Preprocessor::NETWORKS_KEY].is_a?(Hash)

      data = Preprocessor.select_networks(data, networks) unless networks.empty?
      yield Preprocessor.strip_diff_state(data)
    end

    def convert(data, format)
      Tempfile.create(['topolint', ".#{format}"]) do |out|
        out.close
        result = run(data, ['-f', format, '-o', out.path])
        next result unless result.valid?

        text = File.read(out.path, encoding: Encoding::UTF_8)
        Result.new(output: text.empty? ? EMPTY_XML : text)
      end
    rescue SystemCallError => e
      raise ExecutionError, "cannot convert data: #{e.message}"
    end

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

    def run(data, options = [])
      Tempfile.create(['topolint', '.json'], encoding: Encoding::UTF_8) do |file|
        file.write(JSON.generate(data))
        file.close
        stderr, status = execute(command(file.path, options))
        # do not depend on the locale
        parse(stderr.force_encoding(Encoding::UTF_8).scrub, status)
      end
    rescue SystemCallError => e
      raise ExecutionError, "cannot execute yanglint: #{e.message}"
    rescue JSON::JSONError, EncodingError => e
      raise ExecutionError, "cannot write data as JSON: #{e.message}"
    end

    # @return [Array(String, Process::Status)] stderr and status of the command
    def execute(command)
      # in its own process group, to kill also its child processes
      Open3.popen3(*command, pgroup: true) do |stdin, stdout, stderr, wait_thread|
        stdin.close
        readers = [stdout, stderr].map { |io| Thread.new { io.binmode.read } }
        finished = false
        begin
          # a child process may keep the pipes open after the command exits
          finished = join_all([wait_thread, *readers], @timeout)
          raise ExecutionError, "yanglint did not finish in #{@timeout} seconds" unless finished

          [readers.last.value, wait_thread.value]
        ensure
          # also when interrupted from outside (e.g. Timeout.timeout)
          stop(wait_thread.pid, readers) unless finished
        end
      end
    end

    # @return [Boolean] true if all threads finished within the timeout (in total)
    def join_all(threads, timeout)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
      threads.all? { |t| t.join([deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC), 0].max) }
    end

    def stop(pid, readers)
      begin
        Process.kill('KILL', -pid)
      rescue Errno::ESRCH
        # no process in the group
      end
      # stop readers before the pipes are closed
      readers.each { |t| t.join(1) || t.kill.join }
    end

    def command(path, options)
      search_dirs = [YANG_DIR, *@extra_modules.map { |f| File.dirname(f) }].uniq
      [@yanglint, *search_dirs.flat_map { |d| ['-p', d] }, '-t', 'data', *options,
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
