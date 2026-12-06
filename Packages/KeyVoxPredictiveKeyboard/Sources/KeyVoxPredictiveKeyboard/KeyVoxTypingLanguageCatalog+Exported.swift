// The letter rows a layout's file holds (`LetterKeyRow`, `LetterKeyLayoutFile`) are declared in the
// catalog target, which reads them without loading a language; hosts that import this module keep
// using them as part of it.
@_exported import KeyVoxTypingLanguageCatalog
