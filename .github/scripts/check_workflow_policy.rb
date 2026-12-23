require 'open3'
require 'yaml'

def check_permissions(permissions, location, codeql: false)
  scoped = permissions.is_a?(Hash) && permissions.all? do |scope, level|
    %w[none read].include?(level) || (codeql && scope == 'security-events' && level == 'write')
  end
  unless scoped
    abort "#{location}: permissions exceed the approved scopes"
  end
  if codeql && permissions['security-events'] != 'write'
    abort "#{location}: CodeQL analysis requires security-events: write"
  end
end

def check_reference(action, location)
  reference = action.fetch('uses')
  pinned = if reference.start_with?('docker://')
             reference.match?(%r{\Adocker://[^@\s]+@sha256:[0-9a-f]{64}\z}i)
           else
             reference.start_with?('./') || reference.match?(%r{\A[^@\s]+/[^@\s]+@[0-9a-f]{40}\z}i)
           end
  abort "#{location}: #{reference} needs an immutable reference" unless pinned
  return unless reference.split('@').first.casecmp('actions/checkout').zero?

  persist = action.dig('with', 'persist-credentials')
  abort "#{location}: checkout requires persist-credentials: false" unless [false, 'false'].include?(persist)
end

Dir['.github/workflows/*.{yaml,yml}'].sort.each do |path|
  workflow = YAML.safe_load(File.read(path), aliases: true)
  # Psych also reads an unquoted 'on' as YAML 1.1 true.
  triggers = workflow.fetch('on') { workflow[true] }
  events = triggers.is_a?(Hash) ? triggers.keys : Array(triggers)
  abort "#{path}: pull_request_target is forbidden" if events.include?('pull_request_target')
  check_permissions(workflow['permissions'], path)

  workflow.fetch('jobs').each do |name, job|
    location = "#{path} jobs.#{name}"
    codeql = File.basename(path) == 'codeql.yml' && name == 'analyze'
    if job.key?('permissions') || codeql
      check_permissions(job['permissions'], location, codeql: codeql)
    end
    check_reference(job, location) if job.key?('uses')
    job.fetch('steps', []).each_with_index do |step, index|
      check_reference(step, "#{location} step #{index + 1}") if step.key?('uses')
    end
  end
end

files, status = Open3.capture2('git', 'ls-files', '-z')
abort 'Could not inspect the git index' unless status.success?
files.split("\0").each do |path|
  name = File.basename(path)
  next if name == '.env.example'
  if name.match?(/\A(?:\.env(?:\..*)?|GoogleService-Info\.plist)\z|\.(?:p8|p12|pfx|pem|key|cer|mobileprovision)\z/i)
    abort "Remove tracked credential or signing file: #{path}"
  end
end
