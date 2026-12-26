# Adds the bundled MLX LLM weights directory to the app target as a *folder reference*
# (blue folder), so Xcode copies the whole directory verbatim into the app bundle at
# <App>.app/Llama-3.2-3B-Instruct-4bit/. App target only — MLX is not linked into the
# Widgets / App Intent extensions, and the weights must not bloat them.
#
# Idempotent: safe to run more than once. Run from the submodule root:
#   ruby add_bundled_model.rb
#
# Fetch the actual weights first with ./fetch_llm_weights.sh (they are gitignored).
require 'xcodeproj'

PROJECT = 'Bhagavad Gita Verses.xcodeproj'
TARGET  = 'Bhagavad Gita Verses'   # app only
MODEL   = 'Shared/Inference/llm/Model/Llama-3.2-3B-Instruct-4bit'
NAME    = 'Llama-3.2-3B-Instruct-4bit'

p   = Xcodeproj::Project.open(PROJECT)
app = p.targets.find { |t| t.name == TARGET } or raise "target #{TARGET} not found"

# Find an existing reference to this path (idempotence), else create a folder reference.
ref = p.files.find { |f| f.path == MODEL }
unless ref
  ref = p.new(Xcodeproj::Project::Object::PBXFileReference)
  ref.path = MODEL
  ref.name = NAME
  ref.source_tree = 'SOURCE_ROOT'          # path is relative to the project dir
  ref.last_known_file_type = 'folder'      # folder REFERENCE — copied verbatim, not compiled
  p.main_group.children << ref
  puts "added folder reference #{MODEL}"
else
  # Keep the type correct even if a prior run/manual add got it wrong.
  ref.last_known_file_type = 'folder'
  puts "folder reference already present: #{MODEL}"
end

phase = app.resources_build_phase
if phase.files_references.include?(ref)
  puts "already in #{TARGET} Resources"
else
  phase.add_file_reference(ref)
  puts "added to #{TARGET} Resources"
end

p.save
puts 'saved.'
