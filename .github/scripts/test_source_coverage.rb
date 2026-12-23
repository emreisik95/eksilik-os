require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'
require 'open3'
require 'rbconfig'
require_relative 'report_source_coverage'

class SourceCoverageTest < Minitest::Test
  REPORTER = File.expand_path('report_source_coverage.rb', __dir__)

  def test_command_requires_an_archive
    _, error, status = Open3.capture3(RbConfig.ruby, REPORTER)
    refute status.success?
    assert_includes error, 'Usage'
  end

  def test_distinct_executable_lines_and_unmapped_files_across_products
    Dir.mktmpdir do |root|
      %w[App Tests].each { |name| Dir.mkdir(File.join(root, name)) }
      files = %w[App/Shared.swift App/Unmapped.swift Tests/Spec.swift]
      files.each { |file| FileUtils.touch(File.join(root, file)) }
      File.write(File.join(root, 'project.yml'), {
        'targets' => {
          'app' => { 'type' => 'application', 'sources' => [{ 'path' => 'App' }] },
          'widget' => { 'type' => 'app-extension', 'sources' => [{ 'path' => 'App/Shared.swift' }] },
          'tests' => { 'type' => 'bundle.unit-test', 'sources' => [{ 'path' => 'Tests' }] }
        }
      }.to_yaml)
      lines = [[1, 0], [1, 1], [2, 0], [3, 0], [5, 0]].map do |number, count|
        { 'isExecutable' => true, 'line' => number, 'executionCount' => count }
      end
      lines << { 'isExecutable' => false, 'line' => 4 }
      archive = { File.join(root, files[0]) => lines, File.join(root, files[2]) => lines }
      report = source_coverage(archive, root)
      archive_file = File.join(root, 'lines.json')
      File.write(archive_file, JSON.generate(archive))
      output, error, status = Open3.capture3(RbConfig.ruby, REPORTER, archive_file, root)
      assert status.success?, error
      assert_equal JSON.parse(JSON.generate(report)), JSON.parse(output)
      assert_equal 1, report[:covered]
      assert_equal 4, report[:executable]
      assert_equal files.first(2), report[:files].keys
      assert_equal [[2, 3], [5, 5]], report[:files][files[0]][:missedLineRanges]
      refute report[:files][files[1]][:mapped]
      assert_raises(RuntimeError) { source_coverage({}, root) }
    end
  end

  def test_missing_or_empty_map_cannot_hide_an_executable_file
    Dir.mktmpdir do |root|
      file = File.join(root, 'Model.swift')
      mapped = File.join(root, 'Counted.swift')
      File.write(mapped, 'func count() -> Int { 1 }')
      File.write(File.join(root, 'project.yml'), {
        'targets' => { 'App' => { 'type' => 'application', 'sources' => [{ 'path' => '.' }] } }
      }.to_yaml)
      archive = { mapped => [{ 'isExecutable' => true, 'line' => 1, 'executionCount' => 1 }] }
      File.write(file, 'enum Route { case topic(id: Int) }')
      assert_equal 1, source_coverage(archive, root)[:executable]
      ['struct Model { var count: Int { 42 } }', 'struct Model { let count = 42 }', 'print(42)'].each do |program|
        File.write(file, program)
        [archive, archive.merge(file => [])].each do |input|
          error = assert_raises(RuntimeError) { source_coverage(input, root) }
          assert_includes error.message, "Missing executable coverage for #{file}"
        end
      end
      File.write(file, 'struct {')
      assert_match(/Could not parse/, assert_raises(RuntimeError) { source_coverage(archive, root) }.message)
      _, success = Open3.capture2(RbConfig.ruby, '-e', 'exit 0')
      Open3.stub(:capture2e, ['', success]) do
        assert_match(/Could not parse/, assert_raises(RuntimeError) { source_coverage(archive, root) }.message)
      end
    end
  end
end
