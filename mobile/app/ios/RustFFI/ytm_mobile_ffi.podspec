# Links the prebuilt Rust engine into Runner. The XCFramework is produced by
# mobile/ffi/build-ios.sh on macOS; it contains static libraries for device
# (arm64) and the Apple Silicon simulator.
Pod::Spec.new do |s|
  s.name             = 'ytm_mobile_ffi'
  s.version          = '0.1.0'
  s.summary          = 'Rust engine shared with the ytm-rs desktop app'
  s.description      = 'Static Rust core (network, search, library, stream resolution) used through a JSON C ABI.'
  s.homepage         = 'https://github.com/grapedjuice/ytm-rs'
  s.license          = { :type => 'GPL-3.0-only' }
  s.author           = 'ytm-rs'
  # Binary-only pod: nothing is fetched, the files live next to this podspec.
  s.source           = { :path => '.' }
  s.platform         = :ios, '15.0'
  s.vendored_frameworks = 'ytm_mobile_ffi.xcframework'
  s.preserve_paths   = 'ytm_mobile_ffi.xcframework'
  # Dart looks these symbols up at runtime; retain them when linking Runner.
  s.user_target_xcconfig = { 'OTHER_LDFLAGS' => '$(inherited) -Wl,-u,_ytm_invoke -Wl,-u,_ytm_free_string' }
end
