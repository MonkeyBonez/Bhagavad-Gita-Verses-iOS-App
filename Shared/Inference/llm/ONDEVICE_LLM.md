# On-device intelligence

The app bundles **no generative LLM weights**. It does not download or run a third-party LLM.

## Guidance selection

`Bhagavad Gita Verses App/Models/GuidanceSearch.swift` uses Apple Foundation Models to rank
the full lesson catalog on iOS 26+ when Apple Intelligence is available. If it is unavailable,
refuses a request, or returns invalid IDs, guidance falls back to the bundled E5 retriever and
MiniLM cross-encoder. These small CoreML models are for retrieval and reranking, not generation.

`GuidanceNeedSorter.swift` also uses Apple Intelligence to classify typed guidance when available;
keyword matching is the fallback. The emotion wheel and color picker already provide categories.

## Explanations

`LessonExplanations.swift` serves prewritten explanations from `lesson_explanations.json`.
`VerseExplanationSheet` displays that text; it does not call any LLM. The app selects the
appropriate prewritten connection for the reader's guidance need. If a lesson has been reworded
and no matching explanation exists, it falls back to that lesson's `why` from `lessons_context.json`.

`VerseLessonMap.swift` still provides the shared verse-to-lesson and context/why lookup used by
the app. The old Llama/MLX backend and its model downloader were removed.
