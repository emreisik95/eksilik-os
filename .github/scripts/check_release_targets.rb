require 'yaml'

module ReleaseTargets
  PRODUCTS = {
    'EksilikApp' => ['emre.isik.Eksilik', 'Eksilik App Store AppGroups 2026'],
    'EksilikWidget' => ['emre.isik.Eksilik.widget', 'Eksilik Widget App Store AppGroups 2026']
  }.freeze
  ORIENTATIONS = %w[Portrait PortraitUpsideDown LandscapeLeft LandscapeRight].map do |name|
    "UIInterfaceOrientation#{name}"
  end.freeze

  def self.check(spec, requested_version: nil, requested_build: nil)
    targets = spec.fetch('targets')
    versions = PRODUCTS.map do |name, (identifier, profile)|
      settings = targets.fetch(name).fetch('settings')
      base = settings.fetch('base')
      release = base.merge(settings.fetch('configs').fetch('release'))
      expected = {
        'PRODUCT_BUNDLE_IDENTIFIER' => identifier,
        'CODE_SIGN_ENTITLEMENTS' => "#{name}.entitlements",
        'TARGETED_DEVICE_FAMILY' => '1,2',
        'CODE_SIGN_IDENTITY' => 'Apple Distribution',
        'DEVELOPMENT_TEAM' => '235UP83FJ4',
        'PROVISIONING_PROFILE_SPECIFIER' => profile
      }
      expected.each do |key, value|
        raise ArgumentError, "#{name}: invalid release #{key}" unless release[key] == value
      end
      %w[MARKETING_VERSION CURRENT_PROJECT_VERSION].map do |key|
        value = base.fetch(key).to_s
        unless !value.empty? && value == release.fetch(key).to_s
          raise ArgumentError, "#{name}: inconsistent #{key} between base and release"
        end
        value
      end
    end
    raise ArgumentError, 'app and widget versions or build numbers differ' unless versions.uniq.size == 1
    version, build = versions.first
    unless requested_version.to_s.empty? || requested_version == version
      raise ArgumentError, 'release input version must match project.yml'
    end
    unless requested_build.to_s.empty? || requested_build == build
      raise ArgumentError, 'release input build number must match project.yml'
    end
    orientations = targets.fetch('EksilikApp').fetch('info').fetch('properties').fetch('UISupportedInterfaceOrientations~ipad')
    raise ArgumentError, 'missing iPad multitasking orientations' unless (ORIENTATIONS - orientations).empty?
    widget = targets.fetch('EksilikWidget').fetch('info').fetch('properties')
    raise ArgumentError, 'widget display name is missing' unless widget['CFBundleDisplayName'] == 'ek$ilik'
    versions.first
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    spec = YAML.safe_load(File.read(ARGV.fetch(0, 'project.yml')), aliases: true)
    coordinates = ReleaseTargets.check(spec, requested_version: ENV['RELEASE_VERSION'], requested_build: ENV['RELEASE_BUILD_NUMBER'])
    puts coordinates.join("\t")
  rescue KeyError, ArgumentError => error
    abort "App Store readiness failed: #{error.message}"
  end
end
