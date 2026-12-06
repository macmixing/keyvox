#ifndef KEYVOX_PREDICTIVE_NATIVE_H
#define KEYVOX_PREDICTIVE_NATIVE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
    KVPK_MAX_SUGGESTIONS = 8,
    KVPK_MAX_TWO_WORD_SUGGESTIONS = 32,
    KVPK_MAX_WORD_BYTES = 128,
};

typedef enum KVPKPredictionMode {
    KVPKPredictionModeCorrection = 0,
    KVPKPredictionModeCompletion = 1,
    KVPKPredictionModeNextWord = 2,
} KVPKPredictionMode;

typedef struct KVPKKeyGeometry {
    int32_t codePoint;
    int32_t x;
    int32_t y;
    int32_t width;
    int32_t height;
} KVPKKeyGeometry;

typedef struct KVPKSuggestion {
    char word[KVPK_MAX_WORD_BYTES];
    int32_t nativeScore;
    int32_t nativeType;
    double rankProbability;
} KVPKSuggestion;

typedef struct KVPKPredictionResult {
    int32_t count;
    KVPKSuggestion suggestions[KVPK_MAX_SUGGESTIONS];
    /// Correction mode only: readings of the typed letters as two words whose space was
    /// missed, in the search's order, then, when the host gave the space bars, the readings
    /// that put the space where a letter was tapped beside one.
    int32_t twoWordCount;
    KVPKSuggestion twoWordSuggestions[KVPK_MAX_TWO_WORD_SUGGESTIONS];
    double automaticCorrectionProbability;
    bool typedWordIsValid;
} KVPKPredictionResult;

typedef struct KVPKWordAnalysis {
    bool wordIsValid;
    double unigramLogProbability;
    double precedingLogProbability;
    bool precedingPairObserved;
    double precedingTrigramLogProbability;
    bool precedingTrigramObserved;
} KVPKWordAnalysis;

typedef void *KVPKEngineRef;

const char *KVPKEngineLastError(void);

KVPKEngineRef KVPKEngineCreate(
    const char *dictionaryPath,
    const char *contextPath,
    const char *correctionRankerPath,
    const char *completionRankerPath,
    const char *actionModelPath,
    /// The typing language's letters, as UTF-8, that single-letter edits of a typed word try,
    /// in the order they are tried.
    const char *editLetters,
    /// The letters, as UTF-8, a short typed word needs one of to be taken as an attempt at a word.
    const char *vowels,
    const KVPKKeyGeometry *keys,
    int32_t keyCount,
    int32_t keyboardWidth,
    int32_t keyboardHeight
);

void KVPKEngineDestroy(KVPKEngineRef engine);

bool KVPKEngineUpdateGeometry(
    KVPKEngineRef engine,
    /// The letter keys, and any space bars with the space as their code point.
    const KVPKKeyGeometry *keys,
    int32_t keyCount,
    int32_t keyboardWidth,
    int32_t keyboardHeight
);

bool KVPKEnginePredict(
    KVPKEngineRef engine,
    const char *typedWord,
    const char *previousWord,
    const char *olderWord,
    const char *oldestWord,
    const int32_t *touchX,
    const int32_t *touchY,
    int32_t touchCount,
    KVPKPredictionMode mode,
    KVPKPredictionResult *result
);

bool KVPKEngineAnalyzeWord(
    KVPKEngineRef engine,
    const char *word,
    const char *previousWord,
    const char *olderWord,
    KVPKWordAnalysis *result
);

/// Replaces the user's own words: their dictionary entries and contact names, in the form
/// they write them. Pass a count of zero to clear them.
bool KVPKEngineSetPersonalWords(
    KVPKEngineRef engine,
    const char *const *words,
    int32_t wordCount
);

/// The bundled dictionary's likeliest words that start with `prefix` (lowercase), likeliest
/// first, at most `maxCount` and at most KVPK_MAX_SUGGESTIONS.
bool KVPKEngineWordsWithPrefix(
    KVPKEngineRef engine,
    const char *prefix,
    int32_t maxCount,
    KVPKPredictionResult *result
);

/// The user's own words that the typed letters and touches could be heading for, found
/// the way the bundled dictionary's words are.
bool KVPKEnginePredictPersonal(
    KVPKEngineRef engine,
    const char *typedWord,
    const int32_t *touchX,
    const int32_t *touchY,
    int32_t touchCount,
    KVPKPredictionResult *result
);

/// Receives one word of the bundled dictionary: its spelling as UTF-8, its probability (0 to
/// 255, already log-scaled), and whether it may be offered (not marked as not a word or as
/// blocked).
typedef void (*KVPKDictionaryWordVisitor)(
    void *context,
    const char *word,
    int32_t probability,
    bool isOfferable
);

/// Calls `visit` with `context` for every word of the bundled dictionary, in the order the
/// dictionary stores them.
bool KVPKEngineForEachDictionaryWord(
    KVPKEngineRef engine,
    void *context,
    KVPKDictionaryWordVisitor visit
);

/// A bundled dictionary opened on its own, without the context model, rankers, or keys an
/// engine loads, only to ask which words it has. Its file stays mapped until it is closed.
typedef void *KVPKDictionaryRef;

/// Opens the dictionary at `dictionaryPath`, or returns null when it cannot.
KVPKDictionaryRef KVPKDictionaryOpen(const char *dictionaryPath);

void KVPKDictionaryClose(KVPKDictionaryRef dictionary);

/// Whether the dictionary has the word of `codePointCount` code points at `codePoints`, as an
/// engine's `wordIsValid` says it of a word.
bool KVPKDictionaryHasWord(
    KVPKDictionaryRef dictionary,
    const int32_t *codePoints,
    int32_t codePointCount
);

#ifdef __cplusplus
}
#endif

#endif
