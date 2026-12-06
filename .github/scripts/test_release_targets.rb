require 'minitest/autorun'
require 'open3'
require 'tempfile'
require_relative 'check_release_targets'

class ReleaseTargetTests < Minitest::Test
  def setup
    @project = YAML.safe_load(File.read(File.expand_path('../../project.yml', __dir__)), aliases: true)
    @app, @widget = @project.fetch('targets').values_at('EksilikApp', 'EksilikWidget')
  end

  def test_current_release_matches_both_inputs
    version = @app.dig('settings', 'base', 'MARKETING_VERSION').to_s
    build = @app.dig('settings', 'base', 'CURRENT_PROJECT_VERSION').to_s
    assert_equal [version, build], ReleaseTargets.check(@project)
    assert_equal [version, build], ReleaseTargets.check(@project, requested_version: version, requested_build: build)
    assert_raises(ArgumentError) { ReleaseTargets.check(@project, requested_version: 'wrong') }
    assert_raises(ArgumentError) { ReleaseTargets.check(@project, requested_build: 'wrong') }
    script = File.join(__dir__, 'check_release_targets.rb')
    path = File.expand_path('../../project.yml', __dir__)
    output, status = Open3.capture2e({'RELEASE_VERSION' => version, 'RELEASE_BUILD_NUMBER' => build}, RbConfig.ruby, script, path)
    assert_predicate status, :success?
    assert_equal [version, build], output.chomp.split("\t")
  end

  def test_rejects_swapped_target_values_and_release_overrides
    %w[PRODUCT_BUNDLE_IDENTIFIER CODE_SIGN_ENTITLEMENTS PROVISIONING_PROFILE_SPECIFIER].each do |key|
      app = @app.dig('settings', 'configs', 'release')
      widget = @widget.dig('settings', 'base').merge(@widget.dig('settings', 'configs', 'release'))
      previous = app.dup
      app[key] = widget.fetch(key)
      assert_match(key, assert_raises(ArgumentError) { ReleaseTargets.check(@project) }.message)
      app.replace(previous)
    end
    @widget.dig('settings', 'configs', 'release')['TARGETED_DEVICE_FAMILY'] = '1'
    assert_raises(ArgumentError) { ReleaseTargets.check(@project) }
  end

  def test_versions_must_be_present_and_consistent
    settings = @widget.fetch('settings')
    settings.fetch('base')['CURRENT_PROJECT_VERSION'] = ''
    assert_raises(ArgumentError) { ReleaseTargets.check(@project) }
    settings.fetch('base')['CURRENT_PROJECT_VERSION'] = 'wrong'
    assert_raises(ArgumentError) { ReleaseTargets.check(@project) }
    settings.dig('configs', 'release')['CURRENT_PROJECT_VERSION'] = 'override'
    assert_raises(ArgumentError) { ReleaseTargets.check(@project) }
  end

  def test_orientations_and_display_name_belong_to_the_correct_product
    info = @app.dig('info', 'properties')
    original = info.fetch('UISupportedInterfaceOrientations~ipad')
    info['UISupportedInterfaceOrientations'] = original
    info['UISupportedInterfaceOrientations~ipad'] = original.drop(1)
    assert_raises(ArgumentError) { ReleaseTargets.check(@project) }
    info['UISupportedInterfaceOrientations~ipad'] = original
    @widget.dig('info', 'properties').delete('CFBundleDisplayName')
    assert_raises(ArgumentError) { ReleaseTargets.check(@project) }
  end

  def test_rejects_a_project_without_the_extension_with_an_actionable_diagnostic
    @project.fetch('targets').delete('EksilikWidget')
    Tempfile.create('release-project') do |file|
      file.write(YAML.dump(@project))
      file.flush
      output, status = Open3.capture2e(RbConfig.ruby, File.join(__dir__, 'check_release_targets.rb'), file.path)
      refute_predicate status, :success?
      assert_includes output, 'EksilikWidget'
    end
  end
end
