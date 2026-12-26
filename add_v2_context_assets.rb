# Wires the V2 context/why asset and its supporting sources into the Xcode project.
#
# Target membership is deliberate:
#   - lessons_context.json + LessonContextIndex.swift → app target only. Only the explanation
#     surface (VerseLessonMap / VerseExplainer, both app-target) reads them; widgets never
#     build explanation prompts, so shipping the asset there would be dead weight.
#   - LessonCorpusMigration.swift → app + Widgets, because WeeklyPickSync calls it and widget
#     processes compute picks without ever running the app's launch-time migrations.
#
# Idempotent: safe to run more than once. Run from the submodule root:
#   ruby add_v2_context_assets.rb
require 'xcodeproj'

PROJECT = 'Bhagavad Gita Verses.xcodeproj'
APP     = 'Bhagavad Gita Verses'
WIDGETS = 'Widgets'
TESTS   = 'BhagavadGitaVersesTests'

RESOURCE = 'Shared/Inference/Retriever/Index/lessons_context.json'
SOURCES  = {
  'Shared/Inference/swift/LessonContextIndex.swift'            => [APP],
  'Shared/Model/LessonCorpusMigration.swift'                   => [APP, WIDGETS],
  'BhagavadGitaVersesTests/LessonCorpusMigrationTests.swift'   => [TESTS],
}

p = Xcodeproj::Project.open(PROJECT)

def target!(project, name)
  project.targets.find { |t| t.name == name } or raise "target #{name} not found"
end

# Reuse an existing reference (by path) so reruns don't duplicate file refs.
def reference(project, path, file_type)
  ref = project.files.find { |f| f.path == path }
  return ref if ref

  ref = project.new(Xcodeproj::Project::Object::PBXFileReference)
  ref.path = path
  ref.name = File.basename(path)
  ref.source_tree = 'SOURCE_ROOT'
  ref.last_known_file_type = file_type
  project.main_group.children << ref
  puts "added file reference #{path}"
  ref
end

# Resource: app target only.
res_ref = reference(p, RESOURCE, 'text.json')
phase = target!(p, APP).resources_build_phase
if phase.files_references.include?(res_ref)
  puts "#{File.basename(RESOURCE)}: already in #{APP} Resources"
else
  phase.add_file_reference(res_ref)
  puts "#{File.basename(RESOURCE)}: added to #{APP} Resources"
end

# Sources, per target membership.
SOURCES.each do |path, target_names|
  src_ref = reference(p, path, 'sourcecode.swift')
  target_names.each do |name|
    t = target!(p, name)
    if t.source_build_phase.files_references.include?(src_ref)
      puts "#{File.basename(path)}: already in #{name} Sources"
    else
      t.source_build_phase.add_file_reference(src_ref)
      puts "#{File.basename(path)}: added to #{name} Sources"
    end
  end
end

p.save
puts 'saved.'
