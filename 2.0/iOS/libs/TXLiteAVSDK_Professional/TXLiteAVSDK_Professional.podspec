Pod::Spec.new do |s|
  s.name = 'TXLiteAVSDK_Professional'
  s.version = '13.6.0'
  s.summary = 'Local TXLiteAVSDK Professional 13.6 dynamic frameworks for AIConversationDemo.'
  s.homepage = 'https://cloud.tencent.com/product/trtc'
  s.documentation_url = 'https://cloud.tencent.com/document/product/647/32173'
  s.license = { :type => 'Proprietary', :text => 'Copyright 2017 Tencent Ltd. All rights reserved.' }
  s.author = { 'Tencent' => 'https://cloud.tencent.com/' }
  s.platform = :ios, '15.0'
  s.source = { :path => '.' }
  s.requires_arc = true

  s.frameworks = [
    'AVFoundation', 'AVKit', 'Accelerate', 'AssetsLibrary', 'MetalKit',
    'SystemConfiguration', 'GLKit', 'CoreServices', 'ReplayKit',
    'AudioToolbox', 'VideoToolbox', 'CoreMotion', 'MetalPerformanceShaders'
  ]
  s.libraries = ['c++', 'resolv', 'sqlite3', 'z']

  s.default_subspecs = 'Professional'

  s.subspec 'Professional' do |professional|
    professional.preserve_paths = 'TXLiteAVSDK_Professional/TXLiteAVSDK_Professional.xcframework'
    professional.source_files = 'TXLiteAVSDK_Professional/TXLiteAVSDK_Professional.xcframework/ios-arm64_armv7/TXLiteAVSDK_Professional.framework/Headers/*.h'
    professional.public_header_files = 'TXLiteAVSDK_Professional/TXLiteAVSDK_Professional.xcframework/ios-arm64_armv7/TXLiteAVSDK_Professional.framework/Headers/*.h'
    professional.vendored_frameworks = [
      'TXLiteAVSDK_Professional/TXLiteAVSDK_Professional.xcframework',
      'TXLiteAVSDK_Professional/TXSoundTouch.xcframework',
      'TXLiteAVSDK_Professional/TXFFmpeg.xcframework'
    ]
    professional.xcconfig = {
      'HEADER_SEARCH_PATHS' => '${PODS_ROOT}/TXLiteAVSDK_Professional/TXLiteAVSDK_Professional/TXLiteAVSDK_Professional.xcframework/ios-arm64_armv7/TXLiteAVSDK_Professional.framework/Headers/'
    }
  end

  s.subspec 'ReplayKitExt' do |replaykit|
    replaykit.preserve_paths = 'TXLiteAVSDK_Professional/TXLiteAVSDK_ReplayKitExt.xcframework'
    replaykit.source_files = 'TXLiteAVSDK_Professional/TXLiteAVSDK_ReplayKitExt.xcframework/ios-arm64_armv7/TXLiteAVSDK_ReplayKitExt.framework/Headers/*.h'
    replaykit.public_header_files = 'TXLiteAVSDK_Professional/TXLiteAVSDK_ReplayKitExt.xcframework/ios-arm64_armv7/TXLiteAVSDK_ReplayKitExt.framework/Headers/*.h'
    replaykit.vendored_frameworks = 'TXLiteAVSDK_Professional/TXLiteAVSDK_ReplayKitExt.xcframework'
    replaykit.xcconfig = {
      'HEADER_SEARCH_PATHS' => '${PODS_ROOT}/TXLiteAVSDK_Professional/TXLiteAVSDK_Professional/TXLiteAVSDK_ReplayKitExt.xcframework/ios-arm64_armv7/TXLiteAVSDK_ReplayKitExt.framework/Headers/'
    }
  end
end
