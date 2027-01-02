# frozen_string_literal: true

require 'rexml/document'

RSpec.describe Topolint::Validator, '#to_xml' do
  subject(:validator) { described_class.new }

  # values are in reverse order of sorting, to find reordering
  let(:actions) do
    [
      { 'community' => { 'action' => 'set', 'name' => 'z' } },
      { 'community' => { 'action' => 'add', 'name' => 'a' } },
      { 'as-path-prepend' => [{ 'asn' => 65_002 }, { 'asn' => 65_001 }] },
      { 'target' => 'accept' }
    ]
  end
  let(:statements) { [{ 'name' => 'z', 'actions' => actions }, { 'name' => 'a' }] }
  let(:node_attr) do
    { 'policy' => [{ 'name' => 'p', 'default' => { 'actions' => actions }, 'statements' => statements }] }
  end
  let(:tp_attr) { { 'import-policy' => %w[z a], 'export-policy' => %w[z a] } }
  let(:node) do
    { 'node-id' => 'R1', 'mddo-topology:bgp-proc-node-attributes' => node_attr,
      'ietf-network-topology:termination-point' => [
        { 'tp-id' => 'p1', 'mddo-topology:bgp-proc-termination-point-attributes' => tp_attr }
      ] }
  end
  let(:data) do
    network = { 'network-id' => 'bgp_proc', 'network-types' => { 'mddo-topology:bgp-proc-network' => {} },
                'node' => [node] }
    { 'ietf-network:networks' => { 'network' => [network] } }
  end

  def texts(xml, xpath)
    REXML::XPath.match(REXML::Document.new(xml), xpath).map(&:text)
  end

  it 'converts valid data into XML of the schema namespaces' do
    result = validator.to_xml(data)
    expect(result).to be_valid
    root = REXML::Document.new(result.output).root
    expect([root.name, root.namespace]).to eq(['networks', 'urn:ietf:params:xml:ns:yang:ietf-network'])
  end

  it 'keeps the order of lists whose order has a meaning' do
    xml = validator.to_xml(data).output
    expect(texts(xml, '//import-policy')).to eq(%w[z a])
    expect(texts(xml, '//export-policy')).to eq(%w[z a])
    expect(texts(xml, '//statements/name')).to eq(%w[z a])
    expect(texts(xml, '//statements/actions/community/name')).to eq(%w[z a])
    expect(texts(xml, '//statements/actions/as-path-prepend/asn')).to eq(%w[65002 65001])
    expect(texts(xml, '//default/actions/community/name')).to eq(%w[z a])
  end

  it 'keeps the order of different kinds of actions' do
    xml = validator.to_xml(data).output
    names = REXML::XPath.match(REXML::Document.new(xml), '//default/actions/*').map(&:name)
    expect(names).to eq(%w[community community as-path-prepend as-path-prepend target])
  end

  it 'returns an XML document for data without any network' do
    [{}, { 'network' => [] }].each do |networks|
      result = validator.to_xml({ 'ietf-network:networks' => networks })
      expect(result).to be_valid
      expect(REXML::Document.new(result.output).root&.name).to eq('networks')
    end
  end

  it 'does not output diff state' do
    node['_diff_state_'] = { 'forward' => 'kept' }
    result = validator.to_xml(data)
    expect(result).to be_valid
    expect(result.output).not_to include('_diff_state_', 'kept')
    expect(node).to have_key('_diff_state_')
  end

  it 'returns messages and no output for invalid data' do
    node['unknown'] = 1
    result = validator.to_xml(data)
    expect(result.messages.map(&:message).join).to include('"unknown" not found')
    expect(result.output).to be_nil
  end

  it 'returns no output for data without networks key' do
    result = validator.to_xml({})
    expect(result).not_to be_valid
    expect(result.output).to be_nil
  end

  it 'does not add output to a result of validation' do
    expect(validator.validate(data).output).to be_nil
  end
end
