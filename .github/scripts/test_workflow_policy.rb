require 'minitest/autorun'
require 'tmpdir'
require 'yaml'
require 'open3'
require 'rbconfig'

class WorkflowPolicyTest < Minitest::Test
  CHECKER = File.expand_path('check_workflow_policy.rb', __dir__)
  CHECKOUT = "actions/checkout@#{'a' * 40}"

  def setup
    @repo = Dir.mktmpdir('eksilik-policy')
    system('git', 'init', '-q', @repo, exception: true)
    FileUtils.mkdir_p(File.join(@repo, '.github/workflows'))
    @steps = [{ 'uses' => CHECKOUT, 'with' => { 'persist-credentials' => false } }]
    @job = { 'runs-on' => 'ubuntu-latest', 'steps' => @steps }
    @workflow = { 'on' => 'push', 'permissions' => { 'contents' => 'read' }, 'jobs' => { 'build' => @job } }
  end

  def teardown
    FileUtils.remove_entry(@repo)
  end

  def check(expected_error = nil, name = 'build.yaml', environment: {})
    File.write(File.join(@repo, '.github/workflows', name), YAML.dump(@workflow))
    output, status = Open3.capture2e(environment, RbConfig.ruby, CHECKER, chdir: @repo)
    if expected_error
      refute status.success?, 'unexpectedly accepted workflow'
      assert_includes output, expected_error
    else
      assert status.success?, output
    end
  end

  def test_local_actions_pinned_actions_and_images
    @steps.concat([
      { 'uses' => './.github/actions/prepare' },
      { 'uses' => "docker://registry.example/tool@sha256:#{'a' * 64}" },
      { 'uses' => "owner/tool/subdir@#{'b' * 40}" },
    ])
    check
  end

  def test_remote_action_requires_full_hex_commit
    ['owner/tool@v1', "owner/tool@#{'z' * 40}", "docker://tool@sha256:#{'z' * 64}"].each do |reference|
      @steps.replace([{ 'uses' => reference }])
      check('immutable')
    end
  end

  def test_reusable_workflow_is_pinned
    @workflow['jobs']['another'] = { 'uses' => 'owner/repo/.github/workflows/shared.yml@main' }
    check('immutable')
  end

  def test_each_checkout_must_disable_credentials
    @steps.first.delete('with')
    @steps << { 'uses' => './another-action', 'with' => { 'persist-credentials' => false } }
    check('persist-credentials')
  end

  def test_forbidden_trigger_and_missing_or_broad_permissions
    @workflow['on'] = ['push', 'pull_request_target']
    check('pull_request_target')
    @workflow['on'] = 'push'
    @workflow.delete('permissions')
    check('permissions')
    @workflow['permissions'] = 'write-all'
    check('permissions')
    @workflow['permissions'] = { 'contents' => 'read', 'pull-requests' => 'read' }
    check
    @workflow['permissions'] = { 'contents' => 'read' }
    @job['permissions'] = { 'contents' => 'write' }
    check('permissions')
  end

  def test_codeql_grant_is_specific_to_analysis_job
    @job['permissions'] = { 'contents' => 'read', 'security-events' => 'write' }
    check('permissions', 'codeql.yml')
    @workflow['jobs'] = { 'analyze' => @job }
    check(nil, 'codeql.yml')
    @job['permissions'] = { 'contents' => 'read' }
    check('security-events', 'codeql.yml')
  end

  def test_unreadable_index_cannot_report_a_clean_repository
    check('Could not inspect the git index', environment: { 'GIT_DIR' => File.join(@repo, 'absent.git') })
  end

  def test_credential_guard_uses_the_index_and_checks_nested_paths
    Dir.mkdir(File.join(@repo, 'nested'))
    %w[.env.example README.md].each { |path| File.write(File.join(@repo, path), '') }
    system('git', '-C', @repo, 'add', '.env.example', 'README.md', exception: true)
    File.write(File.join(@repo, 'local-only.p12'), '')
    check
    %w[nested/key.P12 nested/auth.p8 nested/profile.mobileprovision nested/.env.local nested/GoogleService-Info.plist].each do |path|
      File.write(File.join(@repo, path), '')
      system('git', '-C', @repo, 'add', '--', path, exception: true)
      check(path)
      system('git', '-C', @repo, 'rm', '-q', '--cached', '--', path, exception: true)
    end
  end
end
