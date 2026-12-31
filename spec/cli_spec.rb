# frozen_string_literal: true

require 'stringio'
require 'tempfile'
require 'topolint/cli'

RSpec.describe Topolint::CLI do
  let(:out) { StringIO.new }
  let(:err) { StringIO.new }

  def run(content, *options)
    Tempfile.create(['cli', '.json']) do |file|
      file.write(content)
      file.close
      described_class.new(out: out, err: err).run([*options, file.path])
    end
  end

  it 'exits with 0 for valid data' do
    expect(run('{"ietf-network:networks": {}}')).to eq(0)
    expect(out.string).to include('OK')
  end

  it 'exits with 1 for invalid data and writes messages in json' do
    expect(run('{"ietf-network:networks": {"x": 1}}', '-f', 'json')).to eq(1)
    result = JSON.parse(out.string).values.first
    expect(result['messages'].first).to include('severity' => 'error')
  end

  it 'exits with 2 for broken texts' do
    expect(run('{"ietf-network:networks": {}, "ietf-network:networks": {}}')).to eq(2)
    expect(run("{\"ietf-network:networks\": {\"x\": \"\xff\"}}".b)).to eq(2)
  end

  it 'reports messages with non-ASCII characters' do
    expect(run('{"ietf-network:networks": {"日本語": 1}}')).to eq(1)
    expect(out.string).to include('日本語')
  end

  it 'checks other files even if a file cannot be read' do
    Tempfile.create(['ok', '.json']) do |file|
      file.write('{"ietf-network:networks": {}}')
      file.close
      status = described_class.new(out: out, err: err).run(['/nonexistent.json', file.path])
      expect([status, out.string, err.string]).to match([2, /OK/, /nonexistent/])
    end
  end

  it 'exits with 2 if the file cannot be checked' do
    expect(run('not json')).to eq(2)
    expect(run('{"ietf-network:networks": {}}', '--unknown')).to eq(2)
    expect(described_class.new(out: out, err: err).run([])).to eq(2)
  end
end
