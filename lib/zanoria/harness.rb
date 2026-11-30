# frozen_string_literal: true

require 'fileutils'

module Zanoria
  # Installs the handoff wiring a harness exposes for the automatic session
  # boundary, reusing the `load` / `save` commands the CLI already has.
  #
  # The commands already exist and are not changing: `zanoria load` prints the
  # note and `zanoria save` writes it. What a harness adds is the session
  # boundary, and this module turns a boundary into files a harness can act on.
  module Harness
    Result = Struct.new(:harness, :path, :changed, :created, keyword_init: true) do
      def changed?
        changed
      end

      def created?
        created
      end
    end

    module_function

    # Install the handoff wiring for one harness into the directory `root`.
    #
    # Returns one Result per installed file. Content is compared before
    # writing, so an unchanged file is left byte-identical and reported as
    # changed false, and a missing file is created.
    def install(root:, harness:)
      files = Zanoria::HarnessFiles.handoff_wirings[harness]
      raise Error, "unknown harness #{harness.inspect}" if files.nil?

      files.map { |file| install_file(root: root, harness: harness, file: file) }
    end

    def install_file(root:, harness:, file:)
      path = File.join(root, file.path)
      original = File.exist?(path) ? File.read(path) : nil
      changed = original != file.content
      FileUtils.mkdir_p(File.dirname(path)) unless File.exist?(path)
      File.write(path, file.content) if changed

      Result.new(harness: harness, path: path, changed: changed, created: original.nil?)
    rescue SystemCallError => e
      raise Error, "could not write #{path}: #{e.message}"
    end
  end
end
