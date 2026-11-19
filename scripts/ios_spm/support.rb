#!/usr/bin/env ruby
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'find'
require 'json'
require 'open3'
require 'pathname'
require 'rexml/document'
require 'yaml'
require 'xcodeproj'

module IOSSPM
  SDK_MANIFESTS = [
    'ios/ft_mobile_agent_flutter/Package.swift',
    'packages/ft_session_replay_flutter/ios/ft_session_replay_flutter/Package.swift',
    'example/ios/FTTest/Package.swift'
  ].freeze
  COPY_PATHS = [
    'lib', 'ios', 'pubspec.yaml', 'pubspec.lock', 'LICENSE',
    'packages/ft_session_replay_flutter/lib',
    'packages/ft_session_replay_flutter/ios',
    'packages/ft_session_replay_flutter/pubspec.yaml',
    'packages/ft_session_replay_flutter/LICENSE',
    'example/ios', 'example/pubspec.yaml', 'example/.metadata'
  ].freeze
  EXCLUDED_DIRS = %w[.git .dart_tool .build .swiftpm .symlinks Pods build
                     ephemeral xcuserdata].freeze
  EXCLUDED_FILES = %w[.DS_Store Generated.xcconfig flutter_export_environment.sh
                      GeneratedPluginRegistrant.h GeneratedPluginRegistrant.m].freeze

  def self.write_json(path, value)
    File.write(path, JSON.pretty_generate(value) + "\n")
  end

  def self.source_files(root)
    COPY_PATHS.flat_map do |relative|
      path = File.join(root, relative)
      next [] unless File.exist?(path)

      files = []
      Find.find(path) do |entry|
        if File.directory?(entry) && EXCLUDED_DIRS.include?(File.basename(entry))
          Find.prune
        elsif EXCLUDED_FILES.include?(File.basename(entry))
          next
        elsif File.symlink?(entry)
          raise "Source symlink is not supported: #{entry}"
        elsif File.file?(entry)
          files << Pathname.new(entry).relative_path_from(Pathname.new(root)).to_s
        end
      end
      files
    end.uniq.sort
  end

  def self.fingerprint(root)
    source_files(root).to_h { |relative| [relative, Digest::SHA256.file(File.join(root, relative)).hexdigest] }
  end

  def self.sdk_dependency(root)
    entries = SDK_MANIFESTS.map do |relative|
      text = File.read(File.join(root, relative))
      matches = text.scan(/url:\s*"([^"]+)"\s*,\s*exact:\s*"([^"]+)"/m)
      raise "Expected one exact native SDK dependency in #{relative}" unless matches.length == 1
      { 'url' => matches.first[0], 'version' => matches.first[1] }
    end
    raise 'Native SDK declarations disagree across plugin/FTTest manifests' unless entries.uniq.length == 1
    entries.first
  end

  def self.new_destination(source, destination)
    source = File.realpath(source)
    destination = File.expand_path(destination)
    # Resolve the existing parent before checking containment: a symlink must
    # not turn an apparently external output directory into a source write.
    destination = File.join(File.realpath(File.dirname(destination)), File.basename(destination))
    raise 'Snapshot must be outside the source checkout' if destination == source || destination.start_with?(source + '/')
    raise 'Snapshot destination already exists' if File.exist?(destination) || File.symlink?(destination)
    destination
  end

  def self.snapshot(source, destination)
    source = File.realpath(source)
    destination = new_destination(source, destination)
    files = source_files(source)
    FileUtils.mkdir_p(destination)
    files.each do |relative|
      target = File.join(destination, relative)
      FileUtils.mkdir_p(File.dirname(target))
      FileUtils.cp(File.join(source, relative), target, preserve: true)
    end
  end

  def self.add_product(project, target, name, package = nil)
    existing = target.package_product_dependencies.find { |product| product.product_name == name }
    return existing if existing
    product = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
    product.product_name = name
    product.package = package if package
    target.package_product_dependencies << product
    build_file = project.new(Xcodeproj::Project::Object::PBXBuildFile)
    build_file.product_ref = product
    target.frameworks_build_phase.files << build_file
    product
  end

  def self.local_package(project, path)
    project.root_object.package_references.find do |item|
      item.isa == 'XCLocalSwiftPackageReference' && item.relative_path == path
    end || project.new(Xcodeproj::Project::Object::XCLocalSwiftPackageReference).tap do |item|
      item.relative_path = path
      project.root_object.package_references << item
    end
  end

  def self.prepare_scheme(path, runner)
    document = REXML::Document.new(File.read(path))
    build = document.root.elements['BuildAction']
    raise "Missing BuildAction: #{path}" unless build
    actions = build.elements['PreActions'] || build.add_element('PreActions')
    existing = REXML::XPath.match(actions, 'ExecutionAction').find do |item|
      item.elements['ActionContent']&.attributes&.[]('title') == 'Run Prepare Flutter Framework Script'
    end
    unless existing
      action = actions.add_element('ExecutionAction', 'ActionType' => 'Xcode.IDEStandardExecutionActionsCore.ExecutionActionType.ShellScriptAction')
      content = action.add_element('ActionContent', {
        'title' => 'Run Prepare Flutter Framework Script',
        'scriptText' => '/bin/sh "$FLUTTER_ROOT/packages/flutter_tools/bin/xcode_backend.sh" prepare' + "\n"
      })
      environment = content.add_element('EnvironmentBuildable')
      environment.add_element('BuildableReference', {
        'BuildableIdentifier' => 'primary', 'BlueprintIdentifier' => runner.uuid,
        'BuildableName' => 'Runner.app', 'BlueprintName' => 'Runner',
        'ReferencedContainer' => 'container:Runner.xcodeproj'
      })
    end
    File.open(path, 'w') { |file| document.write(file) }
  end

  def self.configure_project(root, sdk)
    ios = File.join(root, 'example/ios')
    project = Xcodeproj::Project.open(File.join(ios, 'Runner.xcodeproj'))
    targets = %w[Runner FTPluginTests TodayDemoExtension].to_h do |name|
      target = project.targets.find { |item| item.name == name }
      raise "Required Xcode target missing: #{name}" unless target
      [name, target]
    end
    project.targets.each do |target|
      target.shell_script_build_phases.to_a.each do |phase|
        phase.remove_from_project if phase.name.to_s.start_with?('[CP]')
      end
    end
    project.files.to_a.each do |file|
      file.remove_from_project if file.path.to_s.match?(/(?:lib)?Pods[-_\/]|Target Support Files\/Pods/)
    end
    project.objects.to_a.each do |object|
      if object.isa == 'PBXGroup' && object.path == 'Pods' && object.children.empty?
        object.remove_from_project
      end
    end
    configs = project.build_configurations.to_a + project.targets.flat_map { |target| target.build_configurations.to_a }
    configs.each do |config|
      config.base_configuration_reference = nil if config.base_configuration_reference&.path.to_s.include?('Pods')
      current = config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'].to_s
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0' if current.empty? || Gem::Version.new(current) < Gem::Version.new('15.0')
    end
    local_package(project, 'Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage')
    local_package(project, 'FTTest')
    remote = project.root_object.package_references.find do |item|
      item.isa == 'XCRemoteSwiftPackageReference' && item.repositoryURL == sdk.fetch('url')
    end || project.new(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference).tap do |item|
      item.repositoryURL = sdk.fetch('url')
      project.root_object.package_references << item
    end
    remote.requirement = { 'kind' => 'exactVersion', 'version' => sdk.fetch('version') }
    %w[Runner FTPluginTests].each do |name|
      add_product(project, targets.fetch(name), 'FlutterGeneratedPluginSwiftPackage')
      add_product(project, targets.fetch(name), 'FTTest')
    end
    add_product(project, targets.fetch('FTPluginTests'), 'TrueWatchSDK', remote)
    add_product(project, targets.fetch('TodayDemoExtension'), 'TrueWatchWidgetExtension', remote)
    project.save
    %w[Runner FTPluginTests].each do |name|
      prepare_scheme(File.join(ios, "Runner.xcodeproj/xcshareddata/xcschemes/#{name}.xcscheme"), targets.fetch('Runner'))
    end
  end

  def self.prepare(root, host_path)
    sdk = sdk_dependency(root)
    manifest_path = File.join(root, 'example/pubspec.yaml')
    old = YAML.safe_load(File.read(manifest_path))
    manifest = {
      'name' => old.fetch('name'), 'version' => old.fetch('version'),
      'description' => 'Isolated SDK SwiftPM verification host.', 'publish_to' => 'none',
      'environment' => old.fetch('environment'),
      'dependencies' => {
        'flutter' => { 'sdk' => 'flutter' },
        'ft_mobile_agent_flutter' => { 'path' => '../' },
        'ft_session_replay_flutter' => { 'path' => '../packages/ft_session_replay_flutter' }
      },
      'dependency_overrides' => { 'ft_mobile_agent_flutter' => { 'path' => '../' } },
      'dev_dependencies' => { 'flutter_test' => { 'sdk' => 'flutter' } },
      'flutter' => { 'config' => { 'enable-swift-package-manager' => true }, 'uses-material-design' => true }
    }
    File.write(manifest_path, YAML.dump(manifest))
    FileUtils.mkdir_p(File.join(root, 'example/lib'))
    FileUtils.cp(host_path, File.join(root, 'example/lib/spm_verify.dart'))
    %w[Podfile Podfile.lock].each { |name| FileUtils.rm_f(File.join(root, 'example/ios', name)) }
    Dir.glob(File.join(root, 'example/ios/{Flutter,FTPluginTests}/*.xcconfig')).each do |path|
      File.write(path, File.readlines(path).reject { |line| line.include?('Pods/') }.join)
    end
    Dir.glob(File.join(root, 'example/ios/TodayDemo/*.swift')).each do |path|
      File.write(path, File.read(path).gsub(/^import TrueWatchSDK$/, 'import TrueWatchWidgetExtension'))
    end
    workspace = File.join(root, 'example/ios/Runner.xcworkspace/contents.xcworkspacedata')
    document = REXML::Document.new(File.read(workspace))
    REXML::XPath.match(document, '//FileRef').each do |item|
      item.parent.delete_element(item) if item.attributes['location'].to_s.include?('Pods/')
    end
    File.open(workspace, 'w') { |file| document.write(file) }
    configure_project(root, sdk)
    verify_no_pods(root)
    sdk
  end

  def self.verify_no_pods(root)
    ios = File.join(root, 'example/ios')
    %w[Podfile Podfile.lock Pods].each do |name|
      raise "CocoaPods fallback detected: #{name}" if File.exist?(File.join(ios, name))
    end
    project = File.read(File.join(ios, 'Runner.xcodeproj/project.pbxproj'))
    if project.match?(/\[CP\]|\b(?:lib)?Pods[-_\/]|Target Support Files\/Pods|PODS_(?:ROOT|BUILD_DIR)/)
      raise 'CocoaPods wiring remains in Xcode project'
    end
    workspace = File.read(File.join(ios, 'Runner.xcworkspace/contents.xcworkspacedata'))
    raise 'CocoaPods workspace reference remains' if workspace.include?('Pods/')
    Dir.glob(File.join(ios, '{Flutter,FTPluginTests}/*.xcconfig')).each do |path|
      raise "CocoaPods include remains in #{path}" if File.read(path).include?('Pods/')
    end
  end

  def self.verify_dependencies(root, derived_data)
    verify_no_pods(root)
    package = File.read(File.join(root, 'example/ios/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift'))
    %w[ft-mobile-agent-flutter ft-session-replay-flutter FlutterFramework].each do |product|
      raise "Generated Swift package is missing #{product}" unless package.include?("name: \"#{product}\"")
    end
    metadata = JSON.parse(File.read(File.join(root, 'example/.flutter-plugins-dependencies')))
    raise 'Flutter did not enable SwiftPM for iOS' unless metadata.fetch('swift_package_manager_enabled').fetch('ios')
    names = metadata.fetch('plugins').fetch('ios').select { |item| item['native_build'] }.map { |item| item.fetch('name') }.sort
    expected = %w[ft_mobile_agent_flutter ft_session_replay_flutter].sort
    raise "Unexpected native plugins: #{names.inspect}" unless names == expected
    sdk = sdk_dependency(root)
    resolved_files = Dir.glob(File.join(root, 'example/ios/Runner.xcodeproj/**/Package.resolved'))
    resolved_files += Dir.glob(File.join(root, 'example/ios/Runner.xcworkspace/**/Package.resolved'))
    pins = resolved_files.flat_map do |path|
      data = JSON.parse(File.read(path))
      data['pins'] || data.fetch('object', {}).fetch('pins', [])
    end
    pin = pins.find { |item| (item['location'] || item['repositoryURL']) == sdk.fetch('url') }
    raise 'Native SDK is not pinned in Package.resolved' unless pin
    raise 'Resolved native SDK version differs from manifests' unless pin.fetch('state')['version'] == sdk.fetch('version')
    checkout = File.join(derived_data, 'SourcePackages/checkouts/datakit-ios')
    raise 'Resolved native SDK checkout is missing' unless File.file?(File.join(checkout, 'Package.swift'))
    revision = pin.fetch('state').fetch('revision')
    actual, status = Open3.capture2e('git', '-C', checkout, 'rev-parse', 'HEAD')
    raise 'Native SDK checkout does not match Package.resolved revision' unless status.success? && actual.strip == revision
    sdk.merge('revision' => revision, 'native_plugins' => names)
  end

  def self.select_simulator(data, requested = nil)
    devices = data.fetch('devices').select { |runtime, _| runtime.include?('SimRuntime.iOS-') }.values.flatten.select { |item| item['isAvailable'] }
    selected = if requested
                 devices.find { |item| item['udid'] == requested }
               else
                 devices.sort_by { |item| [item['state'] == 'Booted' ? 0 : 1, item['name'].start_with?('iPhone') ? 0 : 1] }.first
               end
    raise "No available iOS simulator#{requested ? " matching #{requested}" : ''}" unless selected
    selected
  end

  def self.verify_tests(data)
    raise 'XCTest did not pass' unless data['result'] == 'Passed' && data.fetch('failedTests').zero?
    raise 'XCTest executed no passing tests' unless data.fetch('passedTests').positive?
    data.slice('result', 'passedTests', 'failedTests', 'skippedTests')
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    command, *args = ARGV
    case command
    when 'destination'
      puts IOSSPM.new_destination(args.fetch(0), args.fetch(1))
    when 'fingerprint'
      IOSSPM.write_json(args.fetch(1), IOSSPM.fingerprint(File.realpath(args.fetch(0))))
    when 'prepare'
      source, destination, host, metadata = args
      IOSSPM.sdk_dependency(source)
      IOSSPM.snapshot(source, destination)
      IOSSPM.write_json(metadata, IOSSPM.prepare(destination, host))
    when 'verify'
      IOSSPM.write_json(args.fetch(2), IOSSPM.verify_dependencies(args.fetch(0), args.fetch(1)))
    when 'simulator'
      selected = IOSSPM.select_simulator(JSON.parse(File.read(args.fetch(0))), args[2])
      IOSSPM.write_json(args.fetch(1), selected)
      puts selected.fetch('udid')
    when 'tests'
      IOSSPM.verify_tests(JSON.parse(File.read(args.fetch(0))))
    when 'flutter-version'
      data = JSON.parse(File.read(args.fetch(0)))
      version = data.fetch('frameworkVersion').match(/\A\d+\.\d+\.\d+/).to_s
      raise 'Flutter 3.44 or later is required' if version.empty? || Gem::Version.new(version) < Gem::Version.new('3.44.0')
    else
      raise "Unknown command: #{command}"
    end
  rescue StandardError => error
    warn "SPM verification: #{error.message}"
    exit 1
  end
end
