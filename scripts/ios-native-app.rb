#!/usr/bin/env ruby
# Idempotently wires the native SwiftUI app into ios/App/App.xcodeproj (spec docs/ios-native-spec.md §2, D5).
#   - App target: drops Capacitor (old delegates/plugins, web assets, storyboards, CapApp-SPM, debug.xcconfig)
#   - App target: compiles every ios/App/BetaTrace/**/*.swift (groups mirror folders) + BetaTrace/Nutrition/foods.json
#   - Shared/DexcomShare + GlucoseLogic in both targets; AICore App only; BetaTraceWidgets/*.swift in the widget
#   - App: iOS 26.0, FoundationModels strong-linked (autolinked), team/bundle id/entitlements unchanged
# Re-run whenever files are added or removed. Only the integrator runs it.
# Usage: ruby scripts/ios-native-app.rb   (needs the xcodeproj gem; falls back to CocoaPods' bundled copy)
begin
  require 'xcodeproj'
rescue LoadError
  home = Dir['/opt/homebrew/Cellar/cocoapods/*/libexec'].max
  abort('xcodeproj gem not found: gem install xcodeproj') if home.nil? || ENV['GEM_HOME'] == home
  exec({ 'GEM_HOME' => home }, RbConfig.ruby, __FILE__, *ARGV) # re-run with CocoaPods' gems
end

TEAM = 'APMKF2YJ55'
WIDGET = 'BetaTraceWidgets'
root = File.expand_path('../ios/App', __dir__)
project = Xcodeproj::Project.open(File.join(root, 'App.xcodeproj'))
app = project.targets.find { |t| t.name == 'App' } or abort('App target missing')
widget = project.targets.find { |t| t.name == WIDGET } or abort("#{WIDGET} target missing")

def top_group(project, path)
  project.main_group.children.find { |g| g.respond_to?(:path) && g.path == path } ||
    project.main_group.new_group(path, path)
end

# Nested group for a relative dir ("Features/Home") under parent; each level's path is its own folder name.
def sub_group(parent, rel)
  rel.split('/').reject(&:empty?).reduce(parent) do |g, name|
    g.children.find { |c| c.is_a?(Xcodeproj::Project::Object::PBXGroup) && c.path == name } || g.new_group(name, name)
  end
end

def file_ref(group, name)
  group.files.find { |f| f.path == name } || group.new_reference(name)
end

def add_source(target, ref) = target.source_build_phase.add_file_reference(ref, true)
def add_resource(target, ref) = target.resources_build_phase.add_file_reference(ref, true)

# --- 1. Remove Capacitor from the App target (files stay on disk until §6 step 6) ---
OLD = %w[AppDelegate.swift SceneDelegate.swift BridgeViewController.swift BetaTraceNativePlugin.swift BetaTraceAIPlugin.swift
         public config.xml capacitor.config.json Main.storyboard LaunchScreen.storyboard debug.xcconfig]
app_group = top_group(project, 'App')
[app.source_build_phase, app.resources_build_phase].each do |phase|
  phase.files.dup.each do |bf|
    ref = bf.file_ref
    name = ref && (ref.respond_to?(:name) && ref.name || ref.path)
    next unless ref && (OLD.include?(name) || OLD.include?(File.basename(ref.path.to_s)))
    next if ref.real_path.to_s.include?('/BetaTrace/') # the new BetaTrace/App/AppDelegate.swift stays
    phase.remove_build_file(bf)
  end
end
project.objects.select { |o| o.is_a?(Xcodeproj::Project::Object::PBXFileReference) || o.is_a?(Xcodeproj::Project::Object::PBXVariantGroup) }
       .select { |r| OLD.include?(r.name) || OLD.include?(File.basename(r.path.to_s)) }
       .reject { |r| r.real_path.to_s.include?('/BetaTrace/') } # never the new BetaTrace/App/AppDelegate.swift
       .each(&:remove_from_project)

app.frameworks_build_phase.files.dup.each do |bf|
  app.frameworks_build_phase.remove_build_file(bf) if bf.product_ref&.product_name == 'CapApp-SPM'
end
app.package_product_dependencies.dup.each { |d| app.package_product_dependencies.delete(d) if d.product_name == 'CapApp-SPM' }
project.root_object.package_references.dup.each do |p|
  project.root_object.package_references.delete(p) if p.respond_to?(:relative_path) && p.relative_path == 'CapApp-SPM'
end
project.objects.select { |o| o.isa == 'XCSwiftPackageProductDependency' && o.product_name == 'CapApp-SPM' }.each(&:remove_from_project)
project.objects.select { |o| o.isa == 'XCLocalSwiftPackageReference' && o.relative_path == 'CapApp-SPM' }.each(&:remove_from_project)

# --- 2. BetaTrace/**/*.swift + foods.json → App ---
bt_dir = File.join(root, 'BetaTrace')
bt_group = top_group(project, 'BetaTrace')
Dir[File.join(bt_dir, '**', '*.swift')].sort.each do |p|
  rel = p.delete_prefix("#{bt_dir}/")
  add_source(app, file_ref(sub_group(bt_group, File.dirname(rel) == '.' ? '' : File.dirname(rel)), File.basename(rel)))
end
foods = File.join(bt_dir, 'Nutrition', 'foods.json')
add_resource(app, file_ref(sub_group(bt_group, 'Nutrition'), 'foods.json')) if File.exist?(foods)

# --- 3. Shared + widget sources ---
shared_group = top_group(project, 'Shared')
widget_group = top_group(project, WIDGET)
%w[DexcomShare.swift GlucoseLogic.swift WidgetConfigStore.swift].each do |f|
  ref = file_ref(shared_group, f)
  add_source(app, ref)
  add_source(widget, ref)
end
add_source(app, file_ref(shared_group, 'AICore.swift')) # App only
Dir[File.join(root, WIDGET, '*.swift')].sort.each { |p| add_source(widget, file_ref(widget_group, File.basename(p))) }

# Privacy manifests (App Store requirement): one per bundle.
add_resource(app, file_ref(app_group, 'PrivacyInfo.xcprivacy'))
add_resource(widget, file_ref(widget_group, 'PrivacyInfo.xcprivacy'))

# Drop build files / refs whose file no longer exists on disk (moves such as BetaTraceWidgets/DexcomShare.swift → Shared/).
[app, widget].each do |t|
  [t.source_build_phase, t.resources_build_phase].each do |phase|
    phase.files.dup.each do |bf|
      ref = bf.file_ref
      next unless ref.is_a?(Xcodeproj::Project::Object::PBXFileReference) && ref.source_tree == '<group>'
      next if File.exist?(ref.real_path)
      phase.remove_build_file(bf)
      ref.remove_from_project
    end
  end
end

# --- 4. Build settings ---
app.build_configurations.each do |c|
  c.base_configuration_reference = nil # debug.xcconfig only set CAPACITOR_DEBUG
  s = c.build_settings
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '26.0'
  s['DEVELOPMENT_TEAM'] = TEAM
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['CODE_SIGN_ENTITLEMENTS'] = 'App/App.entitlements'
  s['SWIFT_VERSION'] = '5.0'
  s.delete('INFOPLIST_KEY_UIMainStoryboardFile')
  s.delete('OTHER_SWIFT_FLAGS') # only carried -D COCOAPODS -DDEBUG; DEBUG comes from SWIFT_ACTIVE_COMPILATION_CONDITIONS
  # FoundationModels is strong now (iOS 26 target); Swift autolinks it, so drop the weak-link flags.
  flags = Array(s['OTHER_LDFLAGS'] || [])
  i = flags.each_cons(2).find_index { |a, b| a == '-weak_framework' && b == 'FoundationModels' }
  flags.slice!(i, 2) if i
  flags.empty? || flags == ['$(inherited)'] ? s.delete('OTHER_LDFLAGS') : s['OTHER_LDFLAGS'] = flags
end

# Release: both bundles share one version (App Store rejects a mismatched extension). The build number is
# overridden per archive by scripts/testflight.sh, so 1 here only matters for local builds.
# iPhone only: the UI is portrait phone-first; "1,2" would demand iPad screenshots + iPad review. iPads still run it in compatibility mode.
[app, widget].each do |t|
  t.build_configurations.each do |c|
    s = c.build_settings
    s['MARKETING_VERSION'] ||= '1.0'
    s['CURRENT_PROJECT_VERSION'] ||= '1'
    s['TARGETED_DEVICE_FAMILY'] = '1'
  end
end

project.save
puts "ok: native app wired into #{project.path} (#{app.source_build_phase.files.count} app sources, #{widget.source_build_phase.files.count} widget sources)"
