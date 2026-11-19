# frozen_string_literal: true

require 'minitest/autorun'
require 'tmpdir'
require_relative 'support'

class IOSSPMTest < Minitest::Test
  SOURCE = File.realpath(File.join(__dir__, '../..'))
  HOST = File.join(__dir__, 'host.dart')

  def setup
    @temporary = Dir.mktmpdir('ios-spm-tooling-test-')
    @root = File.join(@temporary, 'ft_mobile_agent_flutter')
    @before = IOSSPM.fingerprint(SOURCE)
    IOSSPM.snapshot(SOURCE, @root)
  end

  def teardown
    assert_equal @before, IOSSPM.fingerprint(SOURCE), 'Tooling changed source files'
    FileUtils.remove_entry(@temporary)
  end

  def write(relative, contents)
    path = File.join(@root, relative)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, contents)
  end

  def prepare
    IOSSPM.prepare(@root, HOST)
  end

  def test_snapshot_includes_local_sources_but_not_caches_or_generated_files
    assert File.file?(File.join(@root, 'example/ios/Podfile.lock'))
    assert_equal File.read(File.join(SOURCE, 'example/ios/Podfile.lock')), File.read(File.join(@root, 'example/ios/Podfile.lock'))
    %w[Pods Flutter/ephemeral .symlinks Flutter/Generated.xcconfig].each do |relative|
      refute File.exist?(File.join(@root, 'example/ios', relative)), relative
    end
    assert File.file?(File.join(@root, 'example/ios/FTPluginTests/FTPluginTest.swift'))
  end

  def test_destination_guards_existing_source_and_symlinked_parent
    assert_raises(RuntimeError) { IOSSPM.new_destination(SOURCE, @root) }
    assert_raises(RuntimeError) { IOSSPM.new_destination(SOURCE, File.join(SOURCE, 'new-output')) }
    link = File.join(@temporary, 'source-link')
    File.symlink(SOURCE, link)
    assert_raises(RuntimeError) { IOSSPM.new_destination(SOURCE, File.join(link, 'new-output')) }
    assert_equal File.join(File.realpath(@temporary), 'path with spaces'), IOSSPM.new_destination(SOURCE, File.join(@temporary, 'path with spaces'))
  end

  def test_source_symlinks_cannot_escape_snapshot
    File.symlink(@temporary, File.join(@root, 'lib', 'external'))
    assert_raises(RuntimeError) { IOSSPM.source_files(@root) }
  end

  def test_sdk_versions_must_agree
    sdk = IOSSPM.sdk_dependency(@root)
    manifest = IOSSPM::SDK_MANIFESTS.last
    write(manifest, File.read(File.join(@root, manifest)).sub(sdk.fetch('version'), '0.0.0'))
    assert_raises(RuntimeError) { IOSSPM.sdk_dependency(@root) }
  end

  def test_preparation_is_pods_free_and_project_wiring_is_idempotent
    prepare
    project_path = File.join(@root, 'example/ios/Runner.xcodeproj')
    initial = Xcodeproj::Project.open(project_path)
    initial_products = initial.targets.to_h { |target| [target.name, target.package_product_dependencies.map(&:product_name)] }
    IOSSPM.prepare(@root, HOST)
    project = Xcodeproj::Project.open(project_path)
    assert_equal 3, project.build_configurations.length
    assert_equal initial_products, project.targets.to_h { |target| [target.name, target.package_product_dependencies.map(&:product_name)] }
    assert_equal 3, project.root_object.package_references.length
    refute File.read(File.join(project_path, 'project.pbxproj')).include?('/* Pods */')
    %w[Runner FTPluginTests].each do |name|
      target = project.targets.find { |item| item.name == name }
      expected = %w[FlutterGeneratedPluginSwiftPackage FTTest]
      expected << 'TrueWatchSDK' if name == 'FTPluginTests'
      assert_equal expected.sort, target.package_product_dependencies.map(&:product_name).sort
      scheme = REXML::Document.new(File.read(File.join(project_path, "xcshareddata/xcschemes/#{name}.xcscheme")))
      assert_equal 1, REXML::XPath.match(scheme, '//PreActions/ExecutionAction').length
    end
    widget = project.targets.find { |item| item.name == 'TodayDemoExtension' }
    assert_equal ['TrueWatchWidgetExtension'], widget.package_product_dependencies.map(&:product_name)
    project.targets.each do |target|
      target.build_configurations.each do |config|
        assert_operator Gem::Version.new(config.build_settings.fetch('IPHONEOS_DEPLOYMENT_TARGET')), :>=, Gem::Version.new('15.0')
      end
    end
    manifest = YAML.safe_load(File.read(File.join(@root, 'example/pubspec.yaml')))
    assert_equal true, manifest.fetch('flutter').fetch('config').fetch('enable-swift-package-manager')
    assert_equal %w[flutter ft_mobile_agent_flutter ft_session_replay_flutter], manifest.fetch('dependencies').keys.sort
    assert_equal({ 'path' => '../' }, manifest.fetch('dependency_overrides').fetch('ft_mobile_agent_flutter'))
    IOSSPM.verify_no_pods(@root)
    %w[TodayDemo.swift WidgetNetwork.swift].each do |name|
      source = File.read(File.join(@root, 'example/ios/TodayDemo', name))
      assert_includes source, "import TrueWatchWidgetExtension\n"
      refute_includes source, "import TrueWatchSDK\n"
    end
  end

  def test_cocoapods_fallback_is_rejected
    prepare
    %w[Podfile Podfile.lock].each do |name|
      path = File.join(@root, 'example/ios', name)
      File.write(path, '')
      assert_raises(RuntimeError) { IOSSPM.verify_no_pods(@root) }
      FileUtils.rm_f(path)
    end
    workspace = 'example/ios/Runner.xcworkspace/contents.xcworkspacedata'
    write(workspace, '<Workspace><FileRef location="group:Pods/Pods.xcodeproj"/></Workspace>')
    assert_raises(RuntimeError) { IOSSPM.verify_no_pods(@root) }
  end

  def test_pods_framework_or_build_settings_are_rejected
    prepare
    project = 'example/ios/Runner.xcodeproj/project.pbxproj'
    original = File.read(File.join(@root, project))
    %w[Pods_Runner.framework libPods-Runner.a PODS_ROOT].each do |residue|
      write(project, original + "\n// #{residue}\n")
      assert_raises(RuntimeError) { IOSSPM.verify_no_pods(@root) }
    end
  end

  def dependency_evidence
    prepare
    write('example/ios/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift',
          %w[ft-mobile-agent-flutter ft-session-replay-flutter FlutterFramework].map { |name| "name: \"#{name}\"" }.join("\n"))
    @metadata = {
      'swift_package_manager_enabled' => { 'ios' => true },
      'plugins' => { 'ios' => %w[ft_mobile_agent_flutter ft_session_replay_flutter].map { |name| { 'name' => name, 'native_build' => true } } }
    }
    write('example/.flutter-plugins-dependencies', JSON.generate(@metadata))
    @derived = File.join(@temporary, 'DerivedData')
    checkout = File.join(@derived, 'SourcePackages/checkouts/datakit-ios')
    FileUtils.mkdir_p(checkout)
    File.write(File.join(checkout, 'Package.swift'), '// Test checkout')
    git = ['git', '-C', checkout]
    _, status = Open3.capture2e(*git, 'init', '-q')
    assert status.success?
    output, status = Open3.capture2e(*git, '-c', 'user.name=Tooling Test', '-c', 'user.email=tooling@example.invalid',
                                  '-c', 'commit.gpgsign=false', 'commit', '--allow-empty', '-qm', 'Test fixture')
    assert status.success?, output
    revision, = Open3.capture2e(*git, 'rev-parse', 'HEAD')
    sdk = IOSSPM.sdk_dependency(@root)
    @pin = { 'location' => sdk.fetch('url'), 'state' => { 'version' => sdk.fetch('version'), 'revision' => revision.strip } }
    write_pin
  end

  def write_pin
    write('example/ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved', JSON.generate('pins' => [@pin]))
  end

  def test_dependency_provenance_checks_version_and_actual_checkout_revision
    dependency_evidence
    result = IOSSPM.verify_dependencies(@root, @derived)
    assert_equal @pin.fetch('state').fetch('revision'), result.fetch('revision')
    original_version = @pin['state']['version']
    @pin['state']['version'] = '0.0.0'
    write_pin
    assert_raises(RuntimeError) { IOSSPM.verify_dependencies(@root, @derived) }
    @pin['state']['version'] = original_version
    @pin['state']['revision'] = '0' * 40
    write_pin
    assert_raises(RuntimeError) { IOSSPM.verify_dependencies(@root, @derived) }
  end

  def test_dependency_check_rejects_disabled_spm_and_unexpected_native_plugins
    dependency_evidence
    @metadata['swift_package_manager_enabled']['ios'] = false
    write('example/.flutter-plugins-dependencies', JSON.generate(@metadata))
    assert_raises(RuntimeError) { IOSSPM.verify_dependencies(@root, @derived) }
    @metadata['swift_package_manager_enabled']['ios'] = true
    @metadata['plugins']['ios'] << { 'name' => 'unexpected_plugin', 'native_build' => true }
    write('example/.flutter-plugins-dependencies', JSON.generate(@metadata))
    assert_raises(RuntimeError) { IOSSPM.verify_dependencies(@root, @derived) }
  end

  def test_simulator_selection_rejects_invalid_udid_and_non_ios_devices
    data = { 'devices' => {
      'com.apple.CoreSimulator.SimRuntime.iOS-27-0' => [
        { 'name' => 'iPhone 17', 'udid' => 'phone', 'isAvailable' => true, 'state' => 'Shutdown' },
        { 'name' => 'iPad', 'udid' => 'pad', 'isAvailable' => true, 'state' => 'Booted' },
        { 'name' => 'Unavailable', 'udid' => 'unavailable', 'isAvailable' => false }
      ],
      'com.apple.CoreSimulator.SimRuntime.tvOS-27-0' => [
        { 'name' => 'Apple TV', 'udid' => 'tv', 'isAvailable' => true, 'state' => 'Booted' }
      ]
    } }
    assert_equal 'pad', IOSSPM.select_simulator(data).fetch('udid')
    assert_equal 'phone', IOSSPM.select_simulator(data, 'phone').fetch('udid')
    %w[missing unavailable tv].each { |udid| assert_raises(RuntimeError) { IOSSPM.select_simulator(data, udid) } }
    assert_raises(RuntimeError) { IOSSPM.select_simulator('devices' => {}) }
  end

  def test_test_summary_requires_passing_nonempty_tests
    passing = { 'result' => 'Passed', 'passedTests' => 26, 'failedTests' => 0, 'skippedTests' => 0 }
    assert_equal passing, IOSSPM.verify_tests(passing)
    assert_raises(RuntimeError) { IOSSPM.verify_tests(passing.merge('result' => 'Failed')) }
    assert_raises(RuntimeError) { IOSSPM.verify_tests(passing.merge('failedTests' => 1)) }
    assert_raises(RuntimeError) { IOSSPM.verify_tests(passing.merge('passedTests' => 0)) }
    assert_raises(KeyError) { IOSSPM.verify_tests('result' => 'Passed') }
  end
end

class IOSSPMCLITest < Minitest::Test
  SOURCE = IOSSPMTest::SOURCE
  SCRIPT = File.join(SOURCE, 'scripts/verify_ios_spm.sh')

  def setup
    @temporary = Dir.mktmpdir('ios-spm-cli-test-')
    @before = IOSSPM.fingerprint(SOURCE)
  end

  def teardown
    assert_equal @before, IOSSPM.fingerprint(SOURCE)
    FileUtils.remove_entry(@temporary)
  end

  def run_script(*args)
    Open3.capture2e('bash', SCRIPT, *args, chdir: @temporary)
  end

  def test_cli_prepares_two_fresh_copies_with_spaces_from_another_directory
    2.times do |index|
      output = File.join(@temporary, "artifacts with spaces #{index}")
      log, status = run_script('--prepare-only', '--output-dir', output)
      assert status.success?, log
      summary = JSON.parse(File.read(File.join(output, 'summary.json')))
      assert_equal 'prepared', summary.fetch('status')
      assert_equal 0, summary.fetch('exit_code')
      assert_equal File.read(File.join(output, 'source-before.json')), File.read(File.join(output, 'source-after.json'))
      IOSSPM.verify_no_pods(File.join(output, 'ft_mobile_agent_flutter'))
    end
  end

  def test_cli_rejects_invalid_options_and_existing_output_without_writing
    [%w[--unknown], %w[--output-dir], %w[--flutter --prepare-only], ['--output-dir', @temporary]].each do |args|
      _, status = run_script(*args)
      assert_equal 2, status.exitstatus, args.inspect
    end
    assert_empty Dir.children(@temporary)
    _, status = Open3.capture2e({ 'TMPDIR' => SOURCE }, 'bash', SCRIPT, '--prepare-only')
    assert_equal 2, status.exitstatus
  end

  def test_cli_failure_retains_summary_and_source_preservation_evidence
    output = File.join(@temporary, 'failed-run')
    _, status = run_script('--flutter', File.join(@temporary, 'missing-flutter'), '--output-dir', output)
    refute status.success?
    summary = JSON.parse(File.read(File.join(output, 'summary.json')))
    assert_equal 'failed', summary.fetch('status')
    assert_equal 'toolchain', summary.fetch('stage')
    assert_equal 1, summary.fetch('exit_code')
    assert File.file?(File.join(output, 'logs/prepare.log'))
    assert_equal File.read(File.join(output, 'source-before.json')), File.read(File.join(output, 'source-after.json'))
  end
end
