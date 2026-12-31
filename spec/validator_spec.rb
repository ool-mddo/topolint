# frozen_string_literal: true

RSpec.describe Topolint::Validator do
  subject(:validator) { described_class.new }

  let(:node) { { 'node-id' => 'R1', 'mddo-topology:l3-node-attributes' => { 'node-type' => 'node' } } }
  let(:network) do
    { 'network-id' => 'layer3', 'network-types' => { 'mddo-topology:l3-network' => {} }, 'node' => [node] }
  end
  let(:data) { { 'ietf-network:networks' => { 'network' => [network] } } }

  def messages(input, **)
    validator.validate(input, **).messages.map { |m| "#{m.path} #{m.message}" }.join("\n")
  end

  it 'accepts valid data' do
    expect(validator.validate(data)).to be_valid
  end

  it 'ignores diff state' do
    node['_diff_state_'] = { 'forward' => 'kept' }
    expect(validator.validate(data)).to be_valid
    expect(node).to have_key('_diff_state_') # input is not changed
  end

  it 'reports unknown keys and type errors at once' do
    node['flag'] = ['firewall']
    node['mddo-topology:l3-node-attributes']['prefix'] = [{ 'prefix' => '10.0.0.0/24', 'metric' => 'x' }]
    expect(messages(data)).to include('"flag" not found', 'Invalid non-number-encoded uint32')
  end

  it 'reports a value out of the type' do
    node['mddo-topology:l3-node-attributes']['node-type'] = 'router'
    expect(messages(data)).to include('l3-node-attributes/node-type', 'Invalid union value "router"')
  end

  context 'when yanglint does not finish' do
    # @return [Float] seconds until the validator gives up
    def time_to_give_up(script)
      Dir.mktmpdir do |dir|
        command = File.join(dir, 'slow')
        File.write(command, "#!/bin/sh\n#{script}\n", perm: 0o755)
        slow = described_class.new(yanglint: command, timeout: 0.3)
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        expect { slow.validate({ 'ietf-network:networks' => {} }) }
          .to raise_error(Topolint::ExecutionError, /did not finish/)
        Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      end
    end

    it 'gives up and kills the command' do
      expect(time_to_give_up('sleep 10')).to be < 5
    end

    it 'gives up even if only a child process remains' do
      expect(time_to_give_up("sleep 10 &\nexit 1")).to be < 5
    end
  end

  it 'reports the path of an error whose message contains patterns' do
    node['mddo-topology:l3-node-attributes']['prefix'] = [{ 'prefix' => 'bad' }]
    paths = validator.validate(data).messages.map(&:path)
    expect(paths).to all(match(%r{\A/ietf-network:networks/network.*/prefix(/prefix)?\z}))
  end

  it 'reports the whole path even if a list key contains a parenthesis' do
    node['node-id'] = 'a (/b)'
    node['unknown'] = 1
    expect(validator.validate(data).messages.first.path).to start_with('/ietf-network:networks/').and include('a (/b)')
  end

  it 'rejects data without networks key' do
    expect(validator.validate({ 'networks' => {} })).not_to be_valid
    expect(validator.validate([])).not_to be_valid
  end

  it 'rejects layer3 attributes on other network types' do
    network.delete('network-types')
    expect(validator.validate(data)).not_to be_valid
  end

  it 'validates only the selected networks' do
    data['ietf-network:networks']['network'] << { 'network-id' => 'other', 'unknown' => 1 }
    expect(validator.validate(data)).not_to be_valid
    expect(validator.validate(data, networks: ['layer3'])).to be_valid
    expect { validator.validate(data, networks: ['none']) }.to raise_error(ArgumentError)
  end

  it 'accepts attributes of additional modules' do
    node['my-extension:memo'] = 'x'
    extended = described_class.new(extra_modules: [File.join(__dir__, 'fixtures/my-extension.yang')])
    expect(validator.validate(data)).not_to be_valid
    expect(extended.validate(data).messages).to eq([])
  end

  it 'does not allow a directory of an additional module to replace bundled schemas' do
    Dir.mktmpdir do |dir|
      extension = File.join(dir, 'my-extension.yang')
      FileUtils.cp(File.join(__dir__, 'fixtures/my-extension.yang'), extension)
      FileUtils.cp(File.join(Topolint::Validator::YANG_DIR, 'mddo-topology-l3.yang'), dir)
      expect { described_class.new(extra_modules: [extension]) }.to raise_error(Topolint::ExecutionError)
    end
  end

  it 'rejects strings which are not IPv6 prefixes' do
    node['mddo-topology:l3-node-attributes']['prefix'] = [{ 'prefix' => '2001:db8::1/64' }]
    expect(validator.validate(data)).to be_valid
    [':::::/64', '12345:/64', '...:/1', ':/0'].each do |value|
      node['mddo-topology:l3-node-attributes']['prefix'] = [{ 'prefix' => value }]
      expect(validator.validate(data)).not_to be_valid, value
    end
  end

  it 'leaves a broken network list to the schema check' do
    data['ietf-network:networks']['network'] = [nil]
    expect(validator.validate(data, networks: ['layer3'])).not_to be_valid
  end

  it 'raises an error if yanglint cannot run' do
    broken = described_class.new(yanglint: '/nonexistent/yanglint')
    expect { broken.validate(data) }.to raise_error(Topolint::ExecutionError)
  end

  it 'raises an error if an additional module is broken' do
    broken = described_class.new(extra_modules: [File.join(__dir__, 'fixtures/broken.yang')])
    expect { broken.validate(data) }.to raise_error(Topolint::ExecutionError)
  end
end
