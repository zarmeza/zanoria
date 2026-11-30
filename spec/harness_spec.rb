# frozen_string_literal: true

require_relative '../lib/zanoria'
require_relative 'spec_helper'

RSpec.describe Zanoria::Harness do
  describe 'install' do
    it 'writes the claude_code session hooks and the manual save trigger' do
      in_repo do |dir|
        results = described_class.install(root: dir, harness: 'claude_code')

        settings = File.join(dir, '.claude', 'settings.json')
        hooks = JSON.parse(File.read(settings))['hooks']
        expect(hooks['SessionStart'].first['hooks'].first['command']).to eq('zanoria load')
        expect(hooks['SessionEnd'].first['hooks'].first['command']).to eq('zanoria save')
        expect(File).to exist(File.join(dir, '.claude', 'commands', 'zanoria-save.md'))

        expect(results.map(&:path)).to contain_exactly(
          settings, File.join(dir, '.claude', 'commands', 'zanoria-save.md')
        )
      end
    end

    it 'writes the codex session hooks' do
      in_repo do |dir|
        results = described_class.install(root: dir, harness: 'codex')

        hooks_path = File.join(dir, '.codex', 'hooks.json')
        hooks = JSON.parse(File.read(hooks_path))['hooks']
        expect(hooks['SessionStart'].first['hooks'].first['command']).to eq('zanoria load')
        expect(hooks['SessionEnd'].first['hooks'].first['command']).to eq('zanoria save')

        expect(results.map(&:path)).to contain_exactly(hooks_path)
      end
    end

    it 'writes the opencode automatic plugin and the manual save trigger' do
      in_repo do |dir|
        results = described_class.install(root: dir, harness: 'opencode')

        plugin = File.join(dir, '.opencode', 'plugins', 'zanoria', 'index.ts')
        expect(File).to exist(plugin)
        source = File.read(plugin)
        expect(source).to include('import { Plugin } from "@opencode/plugin"')
        expect(source).to include('"session.created"')
        expect(source).to include('"session.execution.succeeded"')
        expect(source).to include('"session.execution.interrupted"')
        expect(source).to include('await run(["load"])')
        expect(source).to include('await run(["save"])')

        command = File.join(dir, '.opencode', 'commands', 'zanoria-save.md')
        expect(File).to exist(command)

        expect(results.map(&:path)).to contain_exactly(plugin, command)
      end
    end

    it 'is idempotent: an unchanged file is not rewritten' do
      in_repo do |dir|
        described_class.install(root: dir, harness: 'claude_code')
        second = described_class.install(root: dir, harness: 'claude_code')

        expect(second.map(&:changed?)).to all(be(false))
        expect(second.map(&:created?)).to all(be(false))
      end
    end

    it 'raises for an unknown harness' do
      in_repo do |dir|
        expect { described_class.install(root: dir, harness: 'not_a_harness') }
          .to raise_error(Zanoria::Error, /unknown harness/)
      end
    end
  end
end
