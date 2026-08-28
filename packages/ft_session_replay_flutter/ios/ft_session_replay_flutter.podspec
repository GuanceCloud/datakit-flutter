#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
#
Pod::Spec.new do |s|
  s.name             = 'ft_session_replay_flutter'
  s.version          = '0.1.0'
  s.summary          = 'Flutter Session Replay plugin for Guance mobile SDK'
  s.description      = <<-DESC
Flutter Session Replay plugin for Guance mobile SDK.
                       DESC
  s.homepage         = 'https://www.guance.com/'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Shanghai Guance Information Technology Co.,Ltd' => 'zhangbo@guance.com' }
  s.source           = { :path => '.' }
  s.source_files = 'Classes/**/*'
  s.dependency 'Flutter'
  s.dependency 'GuanceSDK', '1.6.8-alpha.2'
  s.dependency 'GuanceSDK/SessionReplay', '1.6.8-alpha.2'
  s.ios.deployment_target = '12.0'

  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'HEADER_SEARCH_PATHS' => '$(inherited) "${PODS_ROOT}/GuanceSDK" "${PODS_ROOT}/Headers/Public/GuanceSDK"'
  }
  s.swift_version = '5.0'
end
