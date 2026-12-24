#!/usr/bin/env ruby
require 'json'
require 'open3'
require 'yaml'

def verify_unmapped_source(path)
  tree, status = Open3.capture2e('swiftc', '-frontend', '-dump-parse', path)
  raise "Could not parse #{path}: #{tree}" unless status.success? && tree.match?(/^\(source_file\b/)
  # Stored initializers, implemented bodies and top-level code need a coverage map.
  if tree.match?(/^\s*\((?:brace_stmt\b|original_init=|top_level_code_decl\b)/)
    raise "Missing executable coverage for #{path}"
  end
end

# xccov's target totals can count one source line multiple times. The archive
# records physical source lines, including shared files compiled into tests.
def source_coverage(archive, root)
  spec = YAML.safe_load(File.read(File.join(root, 'project.yml')))
  paths = spec.fetch('targets').values.select do |target|
    %w[application app-extension].include?(target.fetch('type'))
  end.flat_map do |target|
    target.fetch('sources').flat_map do |source|
      path = File.expand_path(source.fetch('path'), root)
      File.directory?(path) ? Dir.glob(File.join(path, '**', '*.swift')) : [path]
    end
  end.select { |file| file.end_with?('.swift') }.uniq.sort

  covered = 0
  executable = 0
  files = paths.to_h do |path|
    lines = (archive[path] || []).select { |line| line.fetch('isExecutable') }
    by_number = lines.group_by { |line| line.fetch('line') }
    verify_unmapped_source(path) if by_number.empty?
    missed = by_number.map do |number, regions|
      number unless regions.any? { |region| region.fetch('executionCount').positive? }
    end.compact.sort
    covered += by_number.size - missed.size
    executable += by_number.size
    ranges = missed.slice_when { |a, b| a + 1 != b }.map { |range| [range.first, range.last] }
    [path.delete_prefix(root + '/'), {
      mapped: archive.key?(path), covered: by_number.size - missed.size, executable: by_number.size,
      missedLineRanges: ranges
    }]
  end
  raise 'No production source lines in the archive for this checkout' if executable.zero?

  { covered: covered, executable: executable, files: files }
end

if __FILE__ == $PROGRAM_NAME
  abort 'Usage: report_source_coverage.rb <xccov-archive.json> [source-root]' unless (1..2).cover?(ARGV.length)
  root = File.expand_path(ARGV[1] || File.join(__dir__, '..', '..'))
  puts JSON.pretty_generate(source_coverage(JSON.parse(File.read(ARGV[0])), root))
end
