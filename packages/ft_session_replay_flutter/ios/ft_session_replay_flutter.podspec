#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
#
Pod::Spec.new do |s|
  s.name             = 'ft_session_replay_flutter'
  s.version          = '0.1.0'
  s.summary          = 'Flutter Session Replay plugin for TrueWatch mobile SDK'
  s.description      = <<-DESC
Flutter Session Replay plugin for TrueWatch mobile SDK.
                       DESC
  s.homepage         = 'https://www.truewatch.com/'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Copyright 2025 TRUEWATCH TECHNOLOGY INC PTE. LTD.' => 'brandonzhangdev@gmail.com' }
  s.source           = { :path => '.' }
  s.source_files = 'ft_session_replay_flutter/Sources/**/*.{h,m,swift}'
  s.public_header_files = 'ft_session_replay_flutter/Sources/ft_session_replay_flutter_bridge/include/**/*.h'
  s.dependency 'Flutter'
  s.dependency 'TrueWatchSDK', '1.6.9'
  s.dependency 'TrueWatchSDK/SessionReplay', '1.6.9'
  s.ios.deployment_target = '15.0'

  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'HEADER_SEARCH_PATHS' => '$(inherited) "${PODS_ROOT}/TrueWatchSDK" "${PODS_ROOT}/Headers/Public/TrueWatchSDK"'
  }
  s.swift_version = '5.0'
end
