# frozen_string_literal: true

require 'open3'

# Schema node paths defined by mddo-topology, from the tree output of yanglint
module YangTree
  module_function

  # @return [Array<String>] e.g. "l3-node-attributes/prefix/metric"
  def mddo_paths
    stack = [] # [column, name] of ancestors
    output.lines.filter_map do |line|
      match = line.match(/\+--(?:(?:rw|ro) (?:\(|(?:(?<prefix>[\w-]+):)?(?<name>[\w-]+))|:\()/)
      next unless match

      column = match.begin(0)
      stack.pop while stack.any? && stack.last.first >= column
      # choice and case (names in parentheses) do not appear in data
      next unless match[:prefix] == 'mddo'

      stack.push([column, match[:name]])
      stack.map(&:last).join('/')
    end
  end

  def output
    dir = Topolint::Validator::YANG_DIR
    command = [ENV.fetch('TOPOLINT_YANGLINT', 'yanglint'), '-p', dir, '-f', 'tree',
               *Topolint::Validator::MODULES.map { |m| File.join(dir, m) }]
    stdout, stderr, status = Open3.capture3(*command)
    raise "yanglint failed: #{stderr}" unless status.success?

    stdout
  end
end
