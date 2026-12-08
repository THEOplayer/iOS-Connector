require_relative './THEOplayer-Connector-Version'

Pod::Spec.new do |s|
  s.name             = 'THEOplayer-Connector-Lens'
  s.module_name      = 'THEOplayerConnectorLens'
  s.version          = theoplayer_connector_version
  s.summary          = 'Integration between the THEOplayerSDK and OptiView Lens'

  s.description      = 'This pod gives you access to classes that let you report playback of a THEOplayer instance to OptiView Lens'

  s.homepage         = 'https://github.com/THEOplayer/iOS-Connector'
  s.license          = { :type => 'MIT', :file => 'LICENSE' }
  s.author           = "THEO technologies"
  s.source           = { :git => 'https://github.com/THEOplayer/iOS-Connector.git', :tag => s.version.to_s }

  s.platforms    = { :ios => "15.0", :tvos => "15.0" }

  s.source_files = 'Code/Lens/Source/**/*'

  s.static_framework = true
  s.swift_versions = ['5.10']
  # player.cmcd is public from 11.17.1.
  s.dependency 'THEOplayerSDK-core', "~> 11", ">= 11.17.1"
  # OptiViewLensSDK is published in https://github.com/Dolby-OptiView/cocoapods-specs.
  s.dependency 'OptiViewLensSDK', "~> 1.0"
  s.dependency 'THEOplayer-Connector-Utilities', "~> " + theoplayer_connector_major_minor_version, ">= " + theoplayer_connector_version
end
