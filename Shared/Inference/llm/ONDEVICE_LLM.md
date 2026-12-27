# On-device intelligence

The app bundles **no generative LLM weights**, and no text shown to the reader is ever generated.

## Guidance

`GuidanceSearch.swift` works out what the reader needs, then chooses a lesson with a note for that need.

- **Emotion wheel, color picker:** lessons picked by hand for each feeling (`feeling_lessons.json`).
- **Typed text:** `GuidanceNeedSorter.swift` sorts it into one of twelve needs with Apple Foundation
  Models (iOS 26+), or keywords. The bundled E5 model shortlists the notes for that need. Apple's model
  then picks three; without it, the bundled MiniLM cross-encoder ranks them. If no need can be made
  out, E5 and MiniLM search every lesson.

Apple's model only ever answers with a category word or note numbers. E5 and MiniLM are small CoreML
models for ranking, not generation.

## Explanations

`LessonExplanations.swift` serves prewritten text from `lesson_explanations.json`, by lesson and passage,
and `ExplanationPage.swift` shows it. In the guidance flow it opens with the note for the reader's need,
or a general opener when the lesson has none.
