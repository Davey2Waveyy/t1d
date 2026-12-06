#!/usr/bin/env ruby
# Idempotently wires the native pieces into ios/App/App.xcodeproj (safe to re-run after `npx cap add ios`):
#   - App target: BetaTraceNativePlugin, BetaTraceAIPlugin, BridgeViewController, Shared/WidgetConfigStore,
#     Shared/AICore (App only), weak-linked FoundationModels, entitlements, team, iOS 17
#   - BetaTraceWidgets WidgetKit extension target, embedded via "Embed Foundation Extensions"
# Usage: ruby scripts/ios-add-widgets.rb   (needs the xcodeproj gem; falls back to CocoaPods' bundled copy)
begin
  require 'xcodeproj'
rescue LoadError
  home = Dir['/opt/homebrew/Cellar/cocoapods/*/libexec'].max
  abort('xcodeproj gem not found: gem install xcodeproj') if home.nil? || ENV['GEM_HOME'] == home
  exec({ 'GEM_HOME' => home }, RbConfig.ruby, __FILE__, *ARGV) # re-run with CocoaPods' gems
end

TEAM = 'APMKF2YJ55'
IOS = '17.0'
WIDGET = 'BetaTraceWidgets'
root = File.expand_path('../ios/App', __dir__)
project = Xcodeproj::Project.open(File.join(root, 'App.xcodeproj'))
app = project.targets.find { |t| t.name == 'App' } or abort('App target missing')

def group_for(project, path)
  project.main_group.children.find { |g| g.respond_to?(:path) && g.path == path } ||
    project.main_group.new_group(path, path)
end

def file_ref(group, name)
  group.files.find { |f| f.path == name } || group.new_reference(name)
end

def add_source(target, ref)
  target.source_build_phase.add_file_reference(ref, true) # true = skip if already present
end

app_group = group_for(project, 'App')
shared_group = group_for(project, 'Shared')
widget_group = group_for(project, WIDGET)

# --- App target ---
%w[BetaTraceNativePlugin.swift BetaTraceAIPlugin.swift BridgeViewController.swift].each { |f| add_source(app, file_ref(app_group, f)) }
store = file_ref(shared_group, 'WidgetConfigStore.swift')
add_source(app, store)
add_source(app, file_ref(shared_group, 'AICore.swift')) # App only; the widget doesn't need the model
file_ref(app_group, 'App.entitlements')

project.build_configurations.each { |c| c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = IOS }
app.build_configurations.each do |c|
  s = c.build_settings
  s['IPHONEOS_DEPLOYMENT_TARGET'] = IOS
  s['DEVELOPMENT_TEAM'] = TEAM
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['CODE_SIGN_ENTITLEMENTS'] = 'App/App.entitlements'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  # FoundationModels is iOS 26+; weak-link so the iOS 17 deployment target still launches on 17–25.
  flags = Array(s['OTHER_LDFLAGS'] || '$(inherited)')
  flags.unshift('$(inherited)') unless flags.include?('$(inherited)')
  flags += ['-weak_framework', 'FoundationModels'] unless flags.each_cons(2).include?(['-weak_framework', 'FoundationModels'])
  s['OTHER_LDFLAGS'] = flags
end

# --- Widget extension target ---
widget = project.targets.find { |t| t.name == WIDGET } ||
         project.new_target(:app_extension, WIDGET, :ios, IOS, nil, :swift)

Dir[File.join(root, WIDGET, '*.swift')].sort.each { |p| add_source(widget, file_ref(widget_group, File.basename(p))) }
%w[GlucoseLogic.swift WidgetConfigStore.swift].each { |f| add_source(widget, file_ref(shared_group, f)) }
%w[Info.plist BetaTraceWidgets.entitlements].each { |f| file_ref(widget_group, f) }
# ponytail: no explicit framework links; Swift autolinks WidgetKit/SwiftUI, and xcodeproj's refs pin an SDK version path
widget.frameworks_build_phase.files.dup.each do |bf|
  ref = bf.file_ref
  widget.frameworks_build_phase.remove_build_file(bf)
  ref.remove_from_project if ref && ref.build_files.empty?
end

widget.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.davidcilliers.betatrace.widgets'
  s['INFOPLIST_FILE'] = "#{WIDGET}/Info.plist"
  s['GENERATE_INFOPLIST_FILE'] = 'YES' # merges CFBundle* keys into our Info.plist
  s['INFOPLIST_KEY_CFBundleDisplayName'] = 'BetaTrace'
  s['MARKETING_VERSION'] = '1.0'
  s['CURRENT_PROJECT_VERSION'] = '1'
  s['CODE_SIGN_ENTITLEMENTS'] = "#{WIDGET}/#{WIDGET}.entitlements"
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['DEVELOPMENT_TEAM'] = TEAM
  s['IPHONEOS_DEPLOYMENT_TARGET'] = IOS
  s['SWIFT_VERSION'] = '5.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['SKIP_INSTALL'] = 'YES'
  s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
end

# Embed in the app
app.add_dependency(widget) unless app.dependencies.any? { |d| d.target == widget }
embed = app.copy_files_build_phases.find { |p| p.name == 'Embed Foundation Extensions' } ||
        app.new_copy_files_build_phase('Embed Foundation Extensions').tap { |p| p.symbol_dst_subfolder_spec = :plug_ins }
unless embed.files_references.include?(widget.product_reference)
  embed.add_file_reference(widget.product_reference, true).settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
end

project.save
puts "ok: App + #{WIDGET} wired into #{project.path}"
